package server

import (
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"log/slog"
	"math"
	"net"
	"net/http"
	"runtime"
	"strings"
	"syscall"
	"time"

	"galatama/backend/internal/auth"
	"galatama/backend/internal/clan"
	"galatama/backend/internal/database"
	"galatama/backend/internal/economy"
	"galatama/backend/internal/friends"
	"galatama/backend/internal/inventory"
	"galatama/backend/internal/matchmaking"
	"galatama/backend/internal/redis"
	"galatama/backend/internal/room"
	"galatama/backend/internal/rules"
	"galatama/backend/internal/security"
	"galatama/backend/internal/shop"
	"galatama/backend/internal/tournament"
	"galatama/backend/internal/websocket"
)

type Options struct {
	TrustProxy        bool
	Production        bool
	GoogleClientID    string
	BillingEnabled    bool
	AdsEnabled        bool
	RootCtx           context.Context
	Store             database.Store
	Coordinator       redis.Coordinator
	JWTSecret         string
	AdminAPIKey       string
	AllowedOrigins    []string
	GoogleVerifier    auth.GoogleTokenVerifier
	ReceiptVerifier   shop.ReceiptVerifier
	AdMobSecret       string
	AdMobPublicKeyPEM string
	AdMobAdUnitID     string
	Logger            *slog.Logger
	TickRateHz        int
	ReconnectGrace    time.Duration
	BiteDelayScale    float64
}

type Instance struct {
	trustProxy     bool
	production     bool
	adsEnabled     bool
	billingEnabled bool
	Store          database.Store
	Coordinator    redis.Coordinator
	Auth           *auth.Service
	Economy        *economy.Service
	Retention      *economy.RetentionService
	Seasons        *economy.SeasonManager
	LiveOps        *LiveOpsStore
	Inventory      *inventory.Service
	Shop           *shop.Service
	Monetization   *shop.MonetizationService
	Friends        *friends.Service
	Clan           *clan.Service
	Matchmaking    *matchmaking.Manager
	Gateway        *websocket.Gateway
	Auditor        *security.Auditor
	Logger         *slog.Logger
	AdminAPIKey    string
	AdMobAdUnitID  string
	AllowedOrigins []string
	StartedAt      time.Time
	Handler        http.Handler
}

func NewInstance(opts Options) *Instance {
	if opts.RootCtx == nil {
		opts.RootCtx = context.Background()
	}
	if opts.Logger == nil {
		opts.Logger = slog.Default()
	}
	if opts.Store == nil {
		opts.Store = database.NewMemoryStore()
	}
	if opts.Coordinator == nil {
		opts.Coordinator = redis.NewMemoryCoordinator()
	}
	if opts.JWTSecret == "" {
		opts.JWTSecret = "galatama-dev-jwt-secret-change-in-production"
	}

	auditor := security.NewAuditor(opts.Logger, 1000)
	wsMetrics := &websocket.Metrics{}
	authSvc := auth.NewService(opts.Store, opts.JWTSecret, 24*time.Hour, opts.GoogleVerifier)
	econSvc := economy.NewService(opts.Store)
	retSvc := economy.NewRetentionService(opts.Store)
	seasonMgr := economy.NewSeasonManager(opts.Store, 30)
	liveOps := NewLiveOpsStore(1000)
	invSvc := inventory.NewService(opts.Store)
	shopSvc := shop.NewService(opts.Store, econSvc)
	monSvc := shop.NewMonetizationService(opts.Store, opts.ReceiptVerifier, opts.AdMobSecret)
	if opts.Production {
		monSvc.UseGoogleAdMobKeys()
	} else if opts.AdMobPublicKeyPEM != "" {
		_ = monSvc.SetAdMobECDSAPublicKeyPEM(opts.AdMobPublicKeyPEM)
	}
	friendsSvc := friends.NewService(opts.Store)
	clanSvc := clan.NewService(opts.Store)

	var gw *websocket.Gateway
	mm := matchmaking.NewManager(
		opts.RootCtx,
		opts.Store,
		opts.Coordinator,
		opts.Logger,
		auditor,
		opts.TickRateHz,
		opts.ReconnectGrace,
		func(bytesSent, msgsSent int) {
			if gw != nil {
				gw.RecordRoomBroadcast(bytesSent, msgsSent)
			}
		},
	)
	if opts.BiteDelayScale > 0 {
		mm.SetBiteDelayScale(opts.BiteDelayScale)
	}
	mm.SetBaitProfileLookup(invSvc.LookupBaitProfileForPlayer)
	mm.SetValidCatchHook(retSvc.RecordValidCatch)
	gw = websocket.NewGateway(authSvc, opts.Store, mm, auditor, opts.Logger, wsMetrics)
	if len(opts.AllowedOrigins) > 0 {
		gw.SetAllowedOrigins(opts.AllowedOrigins)
	}

	inst := &Instance{
		trustProxy: opts.TrustProxy, production: opts.Production, adsEnabled: opts.AdsEnabled, billingEnabled: opts.BillingEnabled,
		Store:          opts.Store,
		Coordinator:    opts.Coordinator,
		Auth:           authSvc,
		Economy:        econSvc,
		Retention:      retSvc,
		Seasons:        seasonMgr,
		LiveOps:        liveOps,
		Inventory:      invSvc,
		Shop:           shopSvc,
		Monetization:   monSvc,
		Friends:        friendsSvc,
		Clan:           clanSvc,
		Matchmaking:    mm,
		Gateway:        gw,
		Auditor:        auditor,
		Logger:         opts.Logger,
		AdminAPIKey:    opts.AdminAPIKey,
		AdMobAdUnitID:  strings.TrimSpace(opts.AdMobAdUnitID),
		AllowedOrigins: opts.AllowedOrigins,
		StartedAt:      time.Now().UTC(),
	}
	inst.Handler = inst.buildMux(opts)

	// Drain any undelivered tournament payouts from durable outbox on startup & periodically (B13 crash recovery).
	if outbox, ok := opts.Store.(database.TournamentPayoutOutbox); ok {
		go func() {
			drainOnce := func() {
				dCtx, cancel := context.WithTimeout(opts.RootCtx, 5*time.Second)
				delivered, rem, err := outbox.DrainPendingTournamentPayouts(dCtx, 100)
				cancel()
				if err == nil && delivered > 0 {
					opts.Logger.Info("tournament_payout_outbox_drained", "delivered", delivered, "remaining", rem)
				}
			}
			drainOnce()
			t := time.NewTicker(30 * time.Second)
			defer t.Stop()
			for {
				select {
				case <-opts.RootCtx.Done():
					return
				case <-t.C:
					drainOnce()
				}
			}
		}()
	}

	return inst
}

func (inst *Instance) buildMux(opts Options) http.Handler {
	mux := http.NewServeMux()
	inst.privacyRoutes(mux)
	mobileConfig := map[string]any{"google_web_client_id": opts.GoogleClientID, "billing": opts.BillingEnabled, "ads": opts.AdsEnabled}
	mux.HandleFunc("GET /api/v1/mobile/config", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		writeJSON(w, http.StatusOK, mobileConfig)
	})

	mux.HandleFunc("GET /healthz", inst.handleHealthz)
	mux.HandleFunc("GET /metrics", inst.handleMetrics)
	mux.HandleFunc("GET /ws", inst.Gateway.ServeWS)

	// Auth REST API
	mux.HandleFunc("POST /api/v1/auth/guest", inst.rateLimitHTTP(60, time.Minute, inst.handleAuthGuest))
	mux.HandleFunc("POST /api/v1/auth/google", inst.rateLimitHTTP(60, time.Minute, inst.handleAuthGoogle))
	mux.HandleFunc("POST /api/v1/auth/link/google", inst.Auth.RequireAuth(inst.handleLinkGoogle))
	mux.HandleFunc("POST /api/v1/auth/refresh", inst.rateLimitHTTP(60, time.Minute, inst.handleAuthRefresh))
	mux.HandleFunc("GET /api/v1/me", inst.Auth.RequireAuth(inst.handleGetMe))
	mux.HandleFunc("POST /api/v1/me/profile", inst.Auth.RequireAuth(inst.handleUpdateMyProfile))
	mux.HandleFunc("PUT /api/v1/profile/appearance", inst.Auth.RequireAuth(inst.handleUpdateCharacterAppearance))
	mux.HandleFunc("DELETE /api/v1/me", inst.Auth.RequireAuth(inst.handleDeleteMyAccount))
	mux.HandleFunc("DELETE /api/v1/profile/me", inst.Auth.RequireAuth(inst.handleDeleteMyAccount))

	// Rooms & Matchmaking REST API
	mux.HandleFunc("GET /api/v1/rooms", inst.handleListRooms)
	mux.HandleFunc("POST /api/v1/rooms", inst.Auth.RequireAuth(inst.handleCreateRoom))
	mux.HandleFunc("POST /api/v1/matchmaking/quickplay", inst.Auth.RequireAuth(inst.handleQuickPlay))
	mux.HandleFunc("POST /api/v1/matchmaking/busiest", inst.Auth.RequireAuth(inst.handleBusiestRoom))
	mux.HandleFunc("POST /api/v1/matchmaking/tournament-queue", inst.Auth.RequireAuth(inst.handleTournamentQueue))
	mux.HandleFunc("GET /api/v1/tournaments/schedule", inst.handleTournamentSchedule)

	// Profiles, Catch History, Pond Records (Hall of Fame) & Achievements
	mux.HandleFunc("GET /api/v1/players/{id}", inst.handleGetPublicProfile)
	mux.HandleFunc("GET /api/v1/catches", inst.Auth.RequireAuth(inst.handleGetMyCatches))
	mux.HandleFunc("GET /api/v1/records", inst.handleGetPondRecords)
	mux.HandleFunc("GET /api/v1/leaderboard/global", inst.handleGetGlobalLeaderboard)

	// Inventory, Equipment & Galatama Bait Oplosan Crafting
	mux.HandleFunc("GET /api/v1/inventory", inst.Auth.RequireAuth(inst.handleGetInventory))
	mux.HandleFunc("POST /api/v1/inventory/equip", inst.Auth.RequireAuth(inst.handleEquipGear))
	mux.HandleFunc("POST /api/v1/inventory/equip-bait", inst.Auth.RequireAuth(inst.handleEquipBait))
	mux.HandleFunc("POST /api/v1/baits/test", inst.Auth.RequireAuth(inst.handleTestBaitRecipe))
	mux.HandleFunc("POST /api/v1/baits/craft", inst.Auth.RequireAuth(inst.handleCraftBait))

	// Shop & Economy
	mux.HandleFunc("GET /api/v1/shop/catalog", inst.handleGetShopCatalog)
	mux.HandleFunc("POST /api/v1/shop/buy-equipment", inst.Auth.RequireAuth(inst.handleBuyEquipment))
	mux.HandleFunc("POST /api/v1/shop/repair-equipment", inst.Auth.RequireAuth(inst.handleRepairEquipment))
	mux.HandleFunc("POST /api/v1/shop/buy-ingredient", inst.Auth.RequireAuth(inst.handleBuyIngredient))
	mux.HandleFunc("POST /api/v1/shop/buy-tickets", inst.Auth.RequireAuth(inst.handleBuyTickets))
	mux.HandleFunc("POST /api/v1/shop/buy-vip", inst.Auth.RequireAuth(inst.handleBuyVIP))

	// Social: Friends, Room Invitations, Clans & Chat Moderation
	mux.HandleFunc("GET /api/v1/friends", inst.Auth.RequireAuth(inst.handleListFriends))
	mux.HandleFunc("POST /api/v1/friends/request", inst.Auth.RequireAuth(inst.handleFriendRequest))
	mux.HandleFunc("POST /api/v1/friends/accept", inst.Auth.RequireAuth(inst.handleFriendAccept))
	mux.HandleFunc("POST /api/v1/friends/block", inst.Auth.RequireAuth(inst.handleFriendBlock))
	mux.HandleFunc("POST /api/v1/friends/invite", inst.Auth.RequireAuth(inst.handleFriendRoomInvite))
	mux.HandleFunc("GET /api/v1/clans", inst.handleListClans)
	mux.HandleFunc("GET /api/v1/clans/war", inst.handleGetClanWarStandings)
	mux.HandleFunc("GET /api/v1/clans/war/matches", inst.handleListClanWarMatches)
	mux.HandleFunc("POST /api/v1/clans/war/match", inst.Auth.RequireAuth(inst.handleCreateClanWarMatch))
	mux.HandleFunc("POST /api/v1/clans", inst.Auth.RequireAuth(inst.handleCreateClan))
	mux.HandleFunc("POST /api/v1/clans/join", inst.Auth.RequireAuth(inst.handleJoinClan))
	mux.HandleFunc("POST /api/v1/clans/leave", inst.Auth.RequireAuth(inst.handleLeaveClan))
	mux.HandleFunc("POST /api/v1/social/bait-gift", inst.Auth.RequireAuth(inst.handleGiftBait))
	mux.HandleFunc("POST /api/v1/social/bait-trade", inst.Auth.RequireAuth(inst.handleCreateBaitBarter))
	mux.HandleFunc("GET /api/v1/social/bait-trades", inst.Auth.RequireAuth(inst.handleListBaitTrades))
	mux.HandleFunc("POST /api/v1/social/bait-trade/{id}/accept", inst.Auth.RequireAuth(inst.handleAcceptBaitBarter))
	mux.HandleFunc("POST /api/v1/social/bait-trade/{id}/decline", inst.Auth.RequireAuth(inst.handleDeclineBaitBarter))
	mux.HandleFunc("POST /api/v1/chat/report", inst.Auth.RequireAuth(inst.handleChatReport))

	// Monetization, Retention (7-Day Login & Daily Quests) & Anti-Cheat Observability
	mux.HandleFunc("POST /api/v1/billing/google/verify", inst.Auth.RequireAuth(inst.handleGooglePlayVerify))
	mux.HandleFunc("GET /api/v1/ads/status", inst.Auth.RequireAuth(inst.handleGetAdTicketStatus))
	mux.HandleFunc("GET /api/v1/ads/admob/ssv", inst.handleAdMobSSV)
	mux.HandleFunc("POST /api/v1/ads/admob/ssv", inst.handleAdMobSSV)
	mux.HandleFunc("GET /api/v1/retention/status", inst.Auth.RequireAuth(inst.handleGetRetentionStatus))
	mux.HandleFunc("POST /api/v1/retention/daily-checkin", inst.Auth.RequireAuth(inst.handleDailyCheckIn))
	mux.HandleFunc("POST /api/v1/retention/claim-quest", inst.Auth.RequireAuth(inst.handleClaimDailyQuest))
	mux.HandleFunc("POST /api/v1/retention/claim-season-tier", inst.Auth.RequireAuth(inst.handleClaimSeasonTier))
	mux.HandleFunc("GET /api/v1/season-pass/status", inst.Auth.RequireAuth(inst.handleGetSeasonPassStatus))
	mux.HandleFunc("POST /api/v1/season-pass/claim", inst.Auth.RequireAuth(inst.handleClaimSeasonPassReward))
	mux.HandleFunc("GET /api/v1/season/current", inst.handleGetCurrentSeason)
	mux.HandleFunc("POST /api/v1/season/claim-reward", inst.Auth.RequireAuth(inst.handleClaimSeasonEndReward))
	mux.HandleFunc("GET /api/v1/security/events", inst.Auth.RequireAuth(inst.handleSecurityAuditEvents))

	// Push Notification (FCM) Registration & Client Telemetry / Crash Reporting
	mux.HandleFunc("POST /api/v1/devices/push-token", inst.Auth.RequireAuth(inst.handleRegisterPushToken))
	mux.HandleFunc("POST /api/v1/telemetry/events", inst.rateLimitHTTP(120, time.Minute, inst.handleIngestTelemetry))

	// Admin & Moderation Web Dashboard + Protected Admin JSON API
	mux.HandleFunc("GET /admin", inst.handleAdminDashboardUI)
	mux.HandleFunc("GET /api/v1/admin/overview", inst.requireAdmin(inst.handleAdminOverview))
	mux.HandleFunc("GET /api/v1/admin/players", inst.requireAdmin(inst.handleAdminListPlayers))
	mux.HandleFunc("POST /api/v1/admin/players/{id}/ban", inst.requireAdmin(inst.handleAdminBanPlayer))
	mux.HandleFunc("POST /api/v1/admin/players/{id}/unban", inst.requireAdmin(inst.handleAdminUnbanPlayer))
	mux.HandleFunc("GET /api/v1/admin/chat-reports", inst.requireAdmin(inst.handleAdminListChatReports))
	mux.HandleFunc("POST /api/v1/admin/chat-reports/{id}/resolve", inst.requireAdmin(inst.handleAdminResolveChatReport))
	mux.HandleFunc("GET /api/v1/admin/telemetry", inst.requireAdmin(inst.handleAdminTelemetry))
	mux.HandleFunc("GET /api/v1/admin/security-events", inst.requireAdmin(inst.handleAdminSecurityEvents))
	mux.HandleFunc("POST /api/v1/admin/season/reset", inst.requireAdmin(inst.handleAdminSeasonReset))

	return inst.withSecurityAndRecover(mux)
}

func (inst *Instance) handleHealthz(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()

	tDB := time.Now()
	dbErr := inst.Store.Ping(ctx)
	dbLatMs := math.Round(float64(time.Since(tDB).Microseconds())/10.0) / 100.0

	tRD := time.Now()
	rdErr := inst.Coordinator.Ping(ctx)
	rdLatMs := math.Round(float64(time.Since(tRD).Microseconds())/10.0) / 100.0

	status := "ok"
	code := http.StatusOK
	if dbErr != nil || rdErr != nil {
		status = "degraded"
		code = http.StatusServiceUnavailable
	}
	writeJSON(w, code, map[string]any{
		"status":              status,
		"storage_mode":        inst.Store.Mode(),
		"database_ok":         dbErr == nil,
		"database_latency_ms": dbLatMs,
		"coordinator_mode":    inst.Coordinator.Mode(),
		"redis_ok":            rdErr == nil,
		"redis_latency_ms":    rdLatMs,
		"active_rooms":        inst.Matchmaking.ActiveRoomCount(),
		"active_players":      inst.Matchmaking.ActivePlayerCount(),
		"connected_sockets":   inst.Gateway.Metrics().ConnectedSockets.Load(),
		"uptime_sec":          int64(time.Since(inst.StartedAt).Seconds()),
	})
}

func (inst *Instance) handleMetrics(w http.ResponseWriter, _ *http.Request) {
	var mem runtime.MemStats
	runtime.ReadMemStats(&mem)

	var ru syscall.Rusage
	var cpuUserMs, cpuSysMs int64
	if err := syscall.Getrusage(syscall.RUSAGE_SELF, &ru); err == nil {
		cpuUserMs = int64(ru.Utime.Sec)*1000 + int64(ru.Utime.Usec)/1000
		cpuSysMs = int64(ru.Stime.Sec)*1000 + int64(ru.Stime.Usec)/1000
	}

	m := inst.Gateway.Metrics()
	rmm := inst.Matchmaking.AggregateRoomMetrics()
	writeJSON(w, http.StatusOK, map[string]any{
		"uptime_sec":             time.Since(inst.StartedAt).Seconds(),
		"active_rooms":           inst.Matchmaking.ActiveRoomCount(),
		"active_players":         inst.Matchmaking.ActivePlayerCount(),
		"active_encounters":      rmm.ActiveEncounters,
		"valid_catches_total":    rmm.ValidCatches,
		"foul_hooks_total":       rmm.FoulHooks,
		"escapes_or_snaps_total": rmm.EscapesOrSnaps,
		"room_tick_delay_avg_ms": rmm.TickDelayAvgMs,
		"room_tick_delay_max_ms": rmm.TickDelayMaxMs,
		"room_max_queue_depth":   rmm.MaxCmdQueueDepth,
		"room_dropped_cmds":      rmm.DroppedCmds,
		"connected_sockets":      m.ConnectedSockets.Load(),
		"messages_in":            m.MessagesIn.Load(),
		"messages_out":           m.MessagesOut.Load(),
		"bytes_in":               m.BytesIn.Load(),
		"bytes_out":              m.BytesOut.Load(),
		"errors_out":             m.ErrorsOut.Load(),
		"ws_dropped_frames":      m.DroppedFrames.Load(),
		"ws_queue_high_water":    m.QueueHighWater.Load(),
		"goroutines":             runtime.NumGoroutine(),
		"heap_alloc_bytes":       mem.HeapAlloc,
		"heap_inuse_bytes":       mem.HeapInuse,
		"sys_memory_bytes":       mem.Sys,
		"num_gc":                 mem.NumGC,
		"cpu_user_ms":            cpuUserMs,
		"cpu_sys_ms":             cpuSysMs,
		"security_events":        len(inst.Auditor.RecentEvents()),
	})
}

func (inst *Instance) handleAuthGuest(w http.ResponseWriter, r *http.Request) {
	var req struct {
		DisplayName   string `json:"display_name"`
		GuestDeviceID string `json:"guest_device_id"`
		GuestSecret   string `json:"guest_secret"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	res, err := inst.Auth.RegisterOrRecoverGuest(r.Context(), req.DisplayName, req.GuestDeviceID, req.GuestSecret)
	if err != nil {
		status := http.StatusBadRequest
		if errors.Is(err, auth.ErrInvalidCredentials) {
			status = http.StatusUnauthorized
		} else if errors.Is(err, database.ErrSuspended) {
			status = http.StatusForbidden
		}
		writeError(w, status, "ERR_GUEST_AUTH", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, res)
}

func (inst *Instance) handleAuthGoogle(w http.ResponseWriter, r *http.Request) {
	var req struct {
		IDToken     string `json:"id_token"`
		DisplayName string `json:"display_name"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	res, err := inst.Auth.AuthenticateGoogle(r.Context(), req.IDToken, req.DisplayName)
	if err != nil {
		writeError(w, http.StatusUnauthorized, "ERR_GOOGLE_AUTH", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, res)
}

func (inst *Instance) handleLinkGoogle(w http.ResponseWriter, r *http.Request) {
	claims, ok := auth.ClaimsFromContext(r.Context())
	if !ok {
		writeError(w, http.StatusUnauthorized, "ERR_UNAUTHORIZED", "missing auth claims")
		return
	}
	var req struct {
		IDToken string `json:"id_token"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	res, err := inst.Auth.LinkGoogleAccount(r.Context(), claims.Subject, req.IDToken)
	if err != nil {
		status := http.StatusBadRequest
		if errors.Is(err, database.ErrConflict) || errors.Is(err, database.ErrAlreadyLinked) {
			status = http.StatusConflict
		}
		writeError(w, status, "ERR_LINK_GOOGLE", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, res)
}

func (inst *Instance) handleAuthRefresh(w http.ResponseWriter, r *http.Request) {
	var req struct {
		RefreshToken string `json:"refresh_token"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	res, err := inst.Auth.RefreshSession(r.Context(), req.RefreshToken)
	if err != nil {
		writeError(w, http.StatusUnauthorized, "ERR_REFRESH_FAILED", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, res)
}

func (inst *Instance) handleGetMe(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	u, err := inst.Store.GetUserByID(r.Context(), claims.Subject)
	if err != nil {
		writeError(w, http.StatusNotFound, "ERR_USER_NOT_FOUND", err.Error())
		return
	}
	prof, curr, err := inst.Store.GetProfileAndCurrencies(r.Context(), claims.Subject)
	if err != nil {
		writeError(w, http.StatusNotFound, "ERR_PROFILE_NOT_FOUND", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"user":              u,
		"profile":           prof,
		"currencies":        curr,
		"resumable_room_id": inst.Matchmaking.ResumableRoomForPlayer(claims.Subject),
	})
}

func (inst *Instance) handleListRooms(w http.ResponseWriter, r *http.Request) {
	pondID := strings.TrimSpace(r.URL.Query().Get("pond_id"))
	rtype := room.RoomType(strings.TrimSpace(r.URL.Query().Get("room_type")))
	rooms := inst.Matchmaking.ListPublicRooms(pondID, rtype)
	writeJSON(w, http.StatusOK, map[string]any{
		"ponds":                matchmaking.SupportedPonds,
		"pond_rules":           rules.DefaultPondRulePresets(),
		"rooms":                rooms,
		"total_online_players": inst.Matchmaking.ActivePlayerCount(),
		"busiest_room":         inst.Matchmaking.FindBusiestPublicRoomSummary(),
		"scheduled_event":      tournament.BuildDailySchedule(time.Now()),
	})
}

func (inst *Instance) handleTournamentSchedule(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, tournament.BuildDailySchedule(time.Now()))
}

func (inst *Instance) handleCreateRoom(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		PondID           string `json:"pond_id"`
		RoomType         string `json:"room_type"`
		Password         string `json:"password"`
		MaxPlayers       int    `json:"max_players"`
		RankingMode      string `json:"ranking_mode"`
		DurationSeconds  int    `json:"duration_seconds"`
		BracketMode      bool   `json:"bracket_mode"`
		QualifierSeconds int    `json:"qualifier_seconds"`
		FinalistCut      int    `json:"finalist_cut"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	rm, err := inst.Matchmaking.CreateRoom(r.Context(), matchmaking.CreateRoomSpec{
		PondID:           req.PondID,
		RoomType:         room.RoomType(req.RoomType),
		OwnerPlayerID:    claims.Subject,
		Password:         req.Password,
		MaxPlayers:       req.MaxPlayers,
		RankingMode:      req.RankingMode,
		DurationSeconds:  req.DurationSeconds,
		BracketMode:      req.BracketMode,
		QualifierSeconds: req.QualifierSeconds,
		FinalistCut:      req.FinalistCut,
	})
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_CREATE_ROOM", err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{
		"room": rm.GetSummary(),
	})
}

func (inst *Instance) handleQuickPlay(w http.ResponseWriter, r *http.Request) {
	var req struct {
		PondID   string `json:"pond_id"`
		RoomType string `json:"room_type"`
	}
	_ = decodeJSONBody(r, &req)
	rm, err := inst.Matchmaking.AllocateQuickPlayRoom(r.Context(), req.PondID, room.RoomType(req.RoomType))
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_QUICKPLAY", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"room": rm.GetSummary(),
	})
}

func (inst *Instance) handleBusiestRoom(w http.ResponseWriter, r *http.Request) {
	var req struct {
		FallbackPondID string `json:"fallback_pond_id"`
	}
	_ = decodeJSONBody(r, &req)
	rm, err := inst.Matchmaking.AllocateBusiestPublicRoom(r.Context(), req.FallbackPondID)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BUSIEST_ROOM", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"room":                 rm.GetSummary(),
		"total_online_players": inst.Matchmaking.ActivePlayerCount(),
	})
}

func (inst *Instance) handleTournamentQueue(w http.ResponseWriter, r *http.Request) {
	var req struct {
		PondID  string `json:"pond_id"`
		EventID string `json:"event_id"`
	}
	_ = decodeJSONBody(r, &req)
	if evID := strings.TrimSpace(req.EventID); evID != "" {
		ev, active := tournament.IsScheduledEventActive(evID, time.Now().UTC())
		if ev == nil {
			writeError(w, http.StatusNotFound, "ERR_EVENT_NOT_FOUND", "scheduled tournament event does not exist")
			return
		}
		if !active {
			writeError(w, http.StatusConflict, "ERR_EVENT_NOT_ACTIVE", "scheduled tournament event has not started yet")
			return
		}
		req.PondID = ev.PondID
	}
	rm, err := inst.Matchmaking.AllocateQuickPlayRoom(r.Context(), req.PondID, room.TypeTournament)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_TOURNAMENT_QUEUE", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"room": rm.GetSummary(),
	})
}

func (inst *Instance) rateLimitHTTP(limit int, window time.Duration, next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ip, _, err := net.SplitHostPort(r.RemoteAddr)
		if err != nil || ip == "" {
			ip = r.RemoteAddr
		}
		if inst.trustProxy {
			if real := net.ParseIP(r.Header.Get("X-Real-IP")); real != nil {
				ip = real.String()
			}
		}
		// Bypass tight IP limits for loopback during local 50-player load testing
		if inst.production || ip != "127.0.0.1" && ip != "::1" && ip != "localhost" {
			allowed, err := inst.Coordinator.AllowRateLimit(r.Context(), "http:"+r.URL.Path+":"+ip, limit, window)
			if err == nil && !allowed {
				writeError(w, http.StatusTooManyRequests, "ERR_RATE_LIMITED", "too many requests")
				return
			}
		}
		next(w, r)
	}
}

func (inst *Instance) withSecurityAndRecover(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			if rec := recover(); rec != nil {
				inst.Logger.Error("http_panic_recovered", "panic", rec, "path", r.URL.Path)
				writeError(w, http.StatusInternalServerError, "ERR_INTERNAL", "internal server error")
			}
		}()
		// Standard HTTP hardening headers
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("X-Frame-Options", "DENY")
		w.Header().Set("Referrer-Policy", "no-referrer")

		origin := strings.TrimSpace(r.Header.Get("Origin"))
		if len(inst.AllowedOrigins) == 0 {
			w.Header().Set("Access-Control-Allow-Origin", "*")
		} else if origin != "" {
			for _, allowed := range inst.AllowedOrigins {
				if subtle.ConstantTimeCompare([]byte(allowed), []byte(origin)) == 1 {
					w.Header().Set("Access-Control-Allow-Origin", origin)
					w.Header().Set("Vary", "Origin")
					break
				}
			}
		}
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization, X-Admin-Key")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func decodeJSONBody(r *http.Request, dst any) error {
	defer r.Body.Close()
	dec := json.NewDecoder(http.MaxBytesReader(nil, r.Body, 32*1024))
	return dec.Decode(dst)
}

func writeJSON(w http.ResponseWriter, status int, body any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(body)
}

func writeError(w http.ResponseWriter, status int, code, message string) {
	writeJSON(w, status, map[string]any{
		"error": map[string]any{
			"code":    code,
			"message": message,
		},
	})
}
