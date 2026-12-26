package server

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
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
	"galatama/backend/internal/websocket"
)

type Options struct {
	RootCtx            context.Context
	Store              database.Store
	Coordinator        redis.Coordinator
	JWTSecret          string
	GoogleVerifier     auth.GoogleTokenVerifier
	ReceiptVerifier    shop.ReceiptVerifier
	AdMobSecret        string
	AdMobPublicKeyPEM  string
	Logger             *slog.Logger
	TickRateHz         int
	ReconnectGrace     time.Duration
	BiteDelayScale     float64
}

type Instance struct {
	Store        database.Store
	Coordinator  redis.Coordinator
	Auth         *auth.Service
	Economy      *economy.Service
	Inventory    *inventory.Service
	Shop         *shop.Service
	Monetization *shop.MonetizationService
	Friends      *friends.Service
	Clan         *clan.Service
	Matchmaking  *matchmaking.Manager
	Gateway      *websocket.Gateway
	Auditor      *security.Auditor
	Logger       *slog.Logger
	StartedAt    time.Time
	Handler      http.Handler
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
	invSvc := inventory.NewService(opts.Store)
	shopSvc := shop.NewService(opts.Store, econSvc)
	monSvc := shop.NewMonetizationService(opts.Store, opts.ReceiptVerifier, opts.AdMobSecret)
	if opts.AdMobPublicKeyPEM != "" {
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
	gw = websocket.NewGateway(authSvc, opts.Store, mm, auditor, opts.Logger, wsMetrics)

	inst := &Instance{
		Store:        opts.Store,
		Coordinator:  opts.Coordinator,
		Auth:         authSvc,
		Economy:      econSvc,
		Inventory:    invSvc,
		Shop:         shopSvc,
		Monetization: monSvc,
		Friends:      friendsSvc,
		Clan:         clanSvc,
		Matchmaking:  mm,
		Gateway:      gw,
		Auditor:      auditor,
		Logger:       opts.Logger,
		StartedAt:    time.Now().UTC(),
	}
	inst.Handler = inst.buildMux()
	return inst
}

func (inst *Instance) buildMux() http.Handler {
	mux := http.NewServeMux()

	mux.HandleFunc("GET /healthz", inst.handleHealthz)
	mux.HandleFunc("GET /metrics", inst.handleMetrics)
	mux.HandleFunc("GET /ws", inst.Gateway.ServeWS)

	// Auth REST API
	mux.HandleFunc("POST /api/v1/auth/guest", inst.rateLimitHTTP(60, time.Minute, inst.handleAuthGuest))
	mux.HandleFunc("POST /api/v1/auth/google", inst.rateLimitHTTP(60, time.Minute, inst.handleAuthGoogle))
	mux.HandleFunc("POST /api/v1/auth/link/google", inst.Auth.RequireAuth(inst.handleLinkGoogle))
	mux.HandleFunc("POST /api/v1/auth/refresh", inst.rateLimitHTTP(60, time.Minute, inst.handleAuthRefresh))
	mux.HandleFunc("GET /api/v1/me", inst.Auth.RequireAuth(inst.handleGetMe))

	// Rooms & Matchmaking REST API
	mux.HandleFunc("GET /api/v1/rooms", inst.handleListRooms)
	mux.HandleFunc("POST /api/v1/rooms", inst.Auth.RequireAuth(inst.handleCreateRoom))
	mux.HandleFunc("POST /api/v1/matchmaking/quickplay", inst.Auth.RequireAuth(inst.handleQuickPlay))
	mux.HandleFunc("POST /api/v1/matchmaking/tournament-queue", inst.Auth.RequireAuth(inst.handleTournamentQueue))

	// Profiles, Catch History, Pond Records (Hall of Fame) & Achievements
	mux.HandleFunc("GET /api/v1/players/{id}", inst.handleGetPublicProfile)
	mux.HandleFunc("GET /api/v1/catches", inst.Auth.RequireAuth(inst.handleGetMyCatches))
	mux.HandleFunc("GET /api/v1/records", inst.handleGetPondRecords)

	// Inventory, Equipment & Galatama Bait Oplosan Crafting
	mux.HandleFunc("GET /api/v1/inventory", inst.Auth.RequireAuth(inst.handleGetInventory))
	mux.HandleFunc("POST /api/v1/inventory/equip", inst.Auth.RequireAuth(inst.handleEquipGear))
	mux.HandleFunc("POST /api/v1/inventory/equip-bait", inst.Auth.RequireAuth(inst.handleEquipBait))
	mux.HandleFunc("POST /api/v1/baits/test", inst.Auth.RequireAuth(inst.handleTestBaitRecipe))
	mux.HandleFunc("POST /api/v1/baits/craft", inst.Auth.RequireAuth(inst.handleCraftBait))

	// Shop & Economy
	mux.HandleFunc("GET /api/v1/shop/catalog", inst.handleGetShopCatalog)
	mux.HandleFunc("POST /api/v1/shop/buy-equipment", inst.Auth.RequireAuth(inst.handleBuyEquipment))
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
	mux.HandleFunc("POST /api/v1/clans", inst.Auth.RequireAuth(inst.handleCreateClan))
	mux.HandleFunc("POST /api/v1/clans/join", inst.Auth.RequireAuth(inst.handleJoinClan))
	mux.HandleFunc("POST /api/v1/clans/leave", inst.Auth.RequireAuth(inst.handleLeaveClan))
	mux.HandleFunc("POST /api/v1/chat/report", inst.Auth.RequireAuth(inst.handleChatReport))

	// Monetization & Anti-Cheat Observability
	mux.HandleFunc("POST /api/v1/billing/google/verify", inst.Auth.RequireAuth(inst.handleGooglePlayVerify))
	mux.HandleFunc("GET /api/v1/ads/admob/ssv", inst.handleAdMobSSV)
	mux.HandleFunc("POST /api/v1/ads/admob/ssv", inst.handleAdMobSSV)
	mux.HandleFunc("GET /api/v1/security/events", inst.Auth.RequireAuth(inst.handleSecurityAuditEvents))

	return withCORSAndRecover(inst.Logger, mux)
}

func (inst *Instance) handleHealthz(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	dbErr := inst.Store.Ping(ctx)
	rdErr := inst.Coordinator.Ping(ctx)
	status := "ok"
	code := http.StatusOK
	if dbErr != nil || rdErr != nil {
		status = "degraded"
		code = http.StatusServiceUnavailable
	}
	writeJSON(w, code, map[string]any{
		"status":            status,
		"storage_mode":      inst.Store.Mode(),
		"coordinator_mode":  inst.Coordinator.Mode(),
		"active_rooms":      inst.Matchmaking.ActiveRoomCount(),
		"active_players":    inst.Matchmaking.ActivePlayerCount(),
		"connected_sockets": inst.Gateway.Metrics().ConnectedSockets.Load(),
		"uptime_sec":        int64(time.Since(inst.StartedAt).Seconds()),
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
	writeJSON(w, http.StatusOK, map[string]any{
		"uptime_sec":        time.Since(inst.StartedAt).Seconds(),
		"active_rooms":      inst.Matchmaking.ActiveRoomCount(),
		"active_players":    inst.Matchmaking.ActivePlayerCount(),
		"connected_sockets": m.ConnectedSockets.Load(),
		"messages_in":       m.MessagesIn.Load(),
		"messages_out":      m.MessagesOut.Load(),
		"bytes_in":          m.BytesIn.Load(),
		"bytes_out":         m.BytesOut.Load(),
		"errors_out":        m.ErrorsOut.Load(),
		"goroutines":        runtime.NumGoroutine(),
		"heap_alloc_bytes":  mem.HeapAlloc,
		"heap_inuse_bytes":  mem.HeapInuse,
		"sys_memory_bytes":  mem.Sys,
		"num_gc":            mem.NumGC,
		"cpu_user_ms":       cpuUserMs,
		"cpu_sys_ms":        cpuSysMs,
		"security_events":   len(inst.Auditor.RecentEvents()),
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
		"ponds":      matchmaking.SupportedPonds,
		"pond_rules": rules.DefaultPondRulePresets(),
		"rooms":      rooms,
	})
}

func (inst *Instance) handleCreateRoom(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		PondID          string `json:"pond_id"`
		RoomType        string `json:"room_type"`
		Password        string `json:"password"`
		MaxPlayers      int    `json:"max_players"`
		RankingMode     string `json:"ranking_mode"`
		DurationSeconds int    `json:"duration_seconds"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	rm, err := inst.Matchmaking.CreateRoom(r.Context(), matchmaking.CreateRoomSpec{
		PondID:          req.PondID,
		RoomType:        room.RoomType(req.RoomType),
		OwnerPlayerID:   claims.Subject,
		Password:        req.Password,
		MaxPlayers:      req.MaxPlayers,
		RankingMode:     req.RankingMode,
		DurationSeconds: req.DurationSeconds,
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

func (inst *Instance) handleTournamentQueue(w http.ResponseWriter, r *http.Request) {
	var req struct {
		PondID string `json:"pond_id"`
	}
	_ = decodeJSONBody(r, &req)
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
		// Bypass tight IP limits for loopback during local 50-player load testing
		if ip != "127.0.0.1" && ip != "::1" && ip != "localhost" {
			allowed, err := inst.Coordinator.AllowRateLimit(r.Context(), "http:"+r.URL.Path+":"+ip, limit, window)
			if err == nil && !allowed {
				writeError(w, http.StatusTooManyRequests, "ERR_RATE_LIMITED", "too many requests")
				return
			}
		}
		next(w, r)
	}
}

func withCORSAndRecover(logger *slog.Logger, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			if rec := recover(); rec != nil {
				logger.Error("http_panic_recovered", "panic", rec, "path", r.URL.Path)
				writeError(w, http.StatusInternalServerError, "ERR_INTERNAL", "internal server error")
			}
		}()
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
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
