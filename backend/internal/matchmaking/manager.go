package matchmaking

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"errors"
	"fmt"
	"log/slog"
	"sort"
	"strings"
	"sync"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/inventory"
	"galatama/backend/internal/leaderboard"
	"galatama/backend/internal/player"
	"galatama/backend/internal/redis"
	"galatama/backend/internal/room"
	"galatama/backend/internal/rules"
	"galatama/backend/internal/security"
)

var (
	ErrRoomNotFound      = errors.New("requested room not found")
	ErrInvalidInviteCode = errors.New("invalid private room invite code")
	ErrWrongRoomPassword = errors.New("incorrect room password")
	ErrInvalidPond       = errors.New("unknown fishing pond id")
)

var SupportedPonds = map[string]string{
	"pond_jakarta_lele": "Kolam Utama Galatama Lele Jakarta",
	"pond_subang":       "Kolam Galatama Subang Jaya",
	"pond_bogor_vip":    "Telaga Babon Bogor VIP",
	"pond_cikole":       "Pemancingan Cikole Asri",
	"pond_bekasi":       "Arena Master Monster Bekasi",
}

type CreateRoomSpec struct {
	PondID           string
	RoomType         room.RoomType
	OwnerPlayerID    string
	Password         string
	MaxPlayers       int
	RankingMode      string
	DurationSeconds  int
	BracketMode      bool
	QualifierSeconds int
	FinalistCut      int
	ClanWar          *room.ClanWarConfig
}

type Manager struct {
	mu             sync.RWMutex
	rootCtx        context.Context
	store          database.Store
	coord          redis.Coordinator
	logger         *slog.Logger
	auditor        *security.Auditor
	rooms          map[string]*room.Room
	byInviteCode   map[string]string // invite_code -> room_id
	playerRoom     map[string]string // player_id -> active/grace room_id
	tickRateHz     int
	reconnectGrace time.Duration
	biteDelayScale float64
	hallOfFame     *leaderboard.HallOfFame
	baitLookup     func(userID, baitID string) inventory.BaitPhysicsProfile
	onValidCatch   func(playerID string, weightKg float64)
	onBroadcast    func(bytesSent, msgsSent int)
}

func NewManager(
	rootCtx context.Context,
	store database.Store,
	coord redis.Coordinator,
	logger *slog.Logger,
	auditor *security.Auditor,
	tickRateHz int,
	reconnectGrace time.Duration,
	onBroadcast func(bytesSent, msgsSent int),
) *Manager {
	if tickRateHz <= 0 {
		tickRateHz = 15
	}
	if reconnectGrace <= 0 {
		reconnectGrace = 60 * time.Second
	}
	hof := leaderboard.NewHallOfFame()
	if store != nil {
		hydCtx, cancel := context.WithTimeout(rootCtx, 3*time.Second)
		if rows, err := store.ListPondBestCatches(hydCtx); err == nil {
			for _, row := range rows {
				hof.RestoreRecord(leaderboard.PondRecordEntry{
					PondID: row.PondID, HolderName: row.HolderName, SpeciesName: row.SpeciesName,
					WeightKg: row.WeightKg, StationID: row.StationID, UpdatedUnix: row.UpdatedUnix,
				})
			}
		} else if logger != nil {
			logger.Warn("hall_of_fame_hydrate_failed", "error", err)
		}
		cancel()
	}
	return &Manager{
		rootCtx:        rootCtx,
		store:          store,
		coord:          coord,
		logger:         logger,
		auditor:        auditor,
		rooms:          make(map[string]*room.Room),
		byInviteCode:   make(map[string]string),
		playerRoom:     make(map[string]string),
		tickRateHz:     tickRateHz,
		reconnectGrace: reconnectGrace,
		biteDelayScale: 1.0,
		hallOfFame:     hof,
		onBroadcast:    onBroadcast,
	}
}

func (m *Manager) SetBiteDelayScale(scale float64) {
	if scale > 0 {
		m.biteDelayScale = scale
	}
}

func (m *Manager) SetBaitProfileLookup(fn func(userID, baitID string) inventory.BaitPhysicsProfile) {
	m.baitLookup = fn
}

func (m *Manager) SetValidCatchHook(fn func(playerID string, weightKg float64)) {
	m.onValidCatch = fn
}

func (m *Manager) HallOfFame() *leaderboard.HallOfFame {
	return m.hallOfFame
}

func (m *Manager) ActiveRoomCount() int {
	m.mu.RLock()
	defer m.mu.RUnlock()
	return len(m.rooms)
}

func (m *Manager) ActivePlayerCount() int {
	m.mu.RLock()
	defer m.mu.RUnlock()
	total := 0
	for _, rm := range m.rooms {
		total += rm.GetSummary().CurrentPlayers
	}
	return total
}

// AggregateRoomMetrics sums live simulation metrics across all active rooms.
func (m *Manager) AggregateRoomMetrics() room.RuntimeMetrics {
	m.mu.RLock()
	defer m.mu.RUnlock()
	var agg room.RuntimeMetrics
	var sumAvg float64
	var counted int
	for _, rm := range m.rooms {
		rmm := rm.GetRuntimeMetrics()
		agg.ActiveEncounters += rmm.ActiveEncounters
		agg.ValidCatches += rmm.ValidCatches
		agg.FoulHooks += rmm.FoulHooks
		agg.EscapesOrSnaps += rmm.EscapesOrSnaps
		agg.DroppedCmds += rmm.DroppedCmds
		if rmm.TickDelayMaxMs > agg.TickDelayMaxMs {
			agg.TickDelayMaxMs = rmm.TickDelayMaxMs
		}
		if rmm.MaxCmdQueueDepth > agg.MaxCmdQueueDepth {
			agg.MaxCmdQueueDepth = rmm.MaxCmdQueueDepth
		}
		sumAvg += rmm.TickDelayAvgMs
		counted++
	}
	if counted > 0 {
		agg.TickDelayAvgMs = float64(int((sumAvg/float64(counted))*1000)) / 1000.0
	}
	return agg
}

// ShutdownAllRooms signals every running room actor to close cleanly and flush room_history.
func (m *Manager) ShutdownAllRooms() {
	m.mu.RLock()
	rooms := make([]*room.Room, 0, len(m.rooms))
	for _, rm := range m.rooms {
		rooms = append(rooms, rm)
	}
	m.mu.RUnlock()
	for _, rm := range rooms {
		rm.Close()
	}
}

func (m *Manager) ResumableRoomForPlayer(playerID string) string {
	m.mu.RLock()
	defer m.mu.RUnlock()
	rid := m.playerRoom[playerID]
	if rid == "" {
		return ""
	}
	if _, exists := m.rooms[rid]; !exists {
		return ""
	}
	return rid
}

func (m *Manager) GetRoom(roomID string) (*room.Room, bool) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	rm, ok := m.rooms[roomID]
	return rm, ok
}

func (m *Manager) ListPublicRooms(pondID string, roomType room.RoomType) []room.Summary {
	m.mu.RLock()
	list := make([]room.Summary, 0, len(m.rooms))
	for _, rm := range m.rooms {
		sum := rm.GetSummary()
		if sum.RoomType == room.TypePrivate || sum.State == room.StateClosed || sum.State == room.StateEnding {
			continue
		}
		if pondID != "" && sum.PondID != pondID {
			continue
		}
		if roomType != "" && sum.RoomType != roomType {
			continue
		}
		list = append(list, sum)
	}
	m.mu.RUnlock()

	sort.Slice(list, func(i, j int) bool {
		if list[i].CurrentPlayers != list[j].CurrentPlayers {
			return list[i].CurrentPlayers > list[j].CurrentPlayers
		}
		return list[i].RoomID < list[j].RoomID
	})
	return list
}

func (m *Manager) CreateRoom(ctx context.Context, spec CreateRoomSpec) (*room.Room, error) {
	if spec.PondID == "" {
		spec.PondID = "pond_subang"
	}
	if _, ok := SupportedPonds[spec.PondID]; !ok {
		return nil, ErrInvalidPond
	}
	if spec.RoomType == "" {
		spec.RoomType = room.TypePublic
	}
	if spec.RoomType == "bracket_tournament" {
		spec.RoomType = room.TypeTournament
		spec.BracketMode = true
	}
	if spec.RoomType == room.TypeDuel {
		spec.MaxPlayers = 2
	} else if spec.RoomType == room.TypeClanWar {
		spec.MaxPlayers = 10
	} else if spec.MaxPlayers <= 0 || spec.MaxPlayers > 50 {
		spec.MaxPlayers = 50
	}

	roomID := "rm_" + string(spec.RoomType) + "_" + randomAlphaNum(8)
	inviteCode := ""
	if spec.RoomType == room.TypePrivate || spec.RoomType == room.TypeDuel {
		inviteCode = strings.ToUpper(randomAlphaNum(6))
	}
	pwHash := ""
	if strings.TrimSpace(spec.Password) != "" {
		pwHash = hashSecret(strings.TrimSpace(spec.Password))
	}

	var tournCfg *room.TournamentConfig
	var tournRec *database.TournamentRecord
	pondRule := rules.ForPond(spec.PondID)
	if spec.RoomType == room.TypeTournament || spec.RoomType == room.TypeDuel {
		mode := spec.RankingMode
		if mode == "" {
			mode = pondRule.TournamentScoringMode
		}
		if mode == "" {
			mode = "heaviest_single"
		}
		dur := spec.DurationSeconds
		if spec.RoomType == room.TypeDuel {
			if dur < 10 {
				dur = 180
			}
		} else {
			minDur := 10
			if spec.BracketMode && spec.QualifierSeconds > 0 {
				minDur = 4
			}
			if dur < minDur {
				dur = pondRule.TournamentDurationSec
			}
			if dur < minDur {
				dur = 900
			}
		}
		tID := newTournamentUUID()
		now := time.Now().UTC()
		titlePrefix := "Turnamen Galatama "
		entryCost := 1
		if spec.RoomType == room.TypeDuel {
			titlePrefix = "Duel 1v1 "
			entryCost = 0
		} else if spec.BracketMode {
			titlePrefix = "Kejuaraan Penyisihan→Final "
		}
		tournCfg = &room.TournamentConfig{
			TournamentID:     tID,
			Title:            titlePrefix + SupportedPonds[spec.PondID],
			RankingMode:      mode,
			DurationSeconds:  dur,
			EntryTicketCost:  entryCost,
			BracketMode:      spec.BracketMode,
			QualifierSeconds: spec.QualifierSeconds,
			FinalistCut:      spec.FinalistCut,
		}
		tournRec = &database.TournamentRecord{
			ID:              tID,
			RoomID:          roomID,
			PondID:          spec.PondID,
			Title:           tournCfg.Title,
			RankingMode:     mode,
			EntryTicketCost: entryCost,
			MaxParticipants: spec.MaxPlayers,
			DurationSeconds: dur,
			Status:          "active",
			StartsAt:        now,
			EndsAt:          now.Add(time.Duration(dur) * time.Second),
		}
	} else if spec.RankingMode != "" {
		// Private / Public rooms also support configurable leaderboard ranking rules
		tournCfg = &room.TournamentConfig{
			RankingMode: spec.RankingMode,
		}
	}

	cfg := room.Config{
		RoomID:         roomID,
		PondID:         spec.PondID,
		RoomType:       spec.RoomType,
		OwnerPlayerID:  spec.OwnerPlayerID,
		InviteCode:     inviteCode,
		PasswordHash:   pwHash,
		MaxPlayers:     spec.MaxPlayers,
		TickRateHz:     m.tickRateHz,
		ReconnectGrace: m.reconnectGrace,
		BiteDelayScale: m.biteDelayScale,
		Store:          m.store,
		HallOfFame:     m.hallOfFame,
		BaitLookup:     m.baitLookup,
		Tournament:     tournCfg,
		ClanWar:        spec.ClanWar,
		OnValidCatch:   m.onValidCatch,
		OnPlayerEvicted: func(rID, pID string) {
			m.clearPlayerMapping(pID, rID)
		},
		OnRoomClosed: func(rID string, peak int) {
			m.handleRoomClosed(rID, inviteCode, peak)
		},
	}

	rm := room.NewRoom(cfg, m.logger, m.auditor, m.onBroadcast)

	m.mu.Lock()
	m.rooms[roomID] = rm
	if inviteCode != "" {
		m.byInviteCode[inviteCode] = roomID
	}
	m.mu.Unlock()

	go rm.Run(m.rootCtx)

	if errRoom := m.store.RecordRoomStart(ctx, database.RoomHistoryRecord{
		RoomID:           roomID,
		PondID:           spec.PondID,
		RoomType:         string(spec.RoomType),
		OwnerUserID:      spec.OwnerPlayerID,
		MaxPlayers:       spec.MaxPlayers,
		PeakPlayers:      0,
		WeatherCondition: "clear",
		WaterTurbidity:   0.32,
		StartedAt:        time.Now().UTC(),
	}); errRoom != nil && m.logger != nil {
		m.logger.Error("record_room_start_failed", "room_id", roomID, "error", errRoom)
	}
	if tournRec != nil && m.store != nil {
		if errT := m.store.CreateTournamentRecord(ctx, *tournRec); errT != nil {
			if m.logger != nil {
				m.logger.Error("create_tournament_record_failed", "room_id", roomID, "tournament_id", tournRec.ID, "error", errT)
			}
			m.mu.Lock()
			delete(m.rooms, roomID)
			if inviteCode != "" {
				delete(m.byInviteCode, inviteCode)
			}
			m.mu.Unlock()
			return nil, fmt.Errorf("persist tournament record: %w", errT)
		}
	}
	m.syncRoomToRedis(rm)
	return rm, nil
}

// AllocateQuickPlayRoom packs players into the fullest non-full active room for (pondID, roomType) before creating a new room.
func (m *Manager) AllocateQuickPlayRoom(ctx context.Context, pondID string, roomType room.RoomType) (*room.Room, error) {
	if pondID == "" {
		pondID = "pond_subang"
	}
	if _, ok := SupportedPonds[pondID]; !ok {
		return nil, ErrInvalidPond
	}
	if roomType == "" || roomType == room.TypePrivate {
		roomType = room.TypePublic
	}
	wantBracket := (roomType == "bracket_tournament")
	actualType := roomType
	if wantBracket {
		actualType = room.TypeTournament
	}

	m.mu.RLock()
	var best *room.Room
	bestCount := -1
	for _, rm := range m.rooms {
		sum := rm.GetSummary()
		if sum.PondID != pondID || sum.RoomType != actualType || sum.HasPassword {
			continue
		}
		if sum.BracketMode != wantBracket {
			continue
		}
		if wantBracket && sum.BracketStage != "" && sum.BracketStage != "QUALIFIER" {
			continue
		}
		if (sum.State == room.StateWaiting || sum.State == room.StateActive) && sum.CurrentPlayers < sum.MaxPlayers {
			if sum.CurrentPlayers > bestCount {
				best = rm
				bestCount = sum.CurrentPlayers
			}
		}
	}
	m.mu.RUnlock()

	if best != nil {
		return best, nil
	}
	maxP := 50
	if actualType == room.TypeDuel {
		maxP = 2
	}
	return m.CreateRoom(ctx, CreateRoomSpec{
		PondID:      pondID,
		RoomType:    actualType,
		MaxPlayers:  maxP,
		BracketMode: wantBracket,
	})
}

// ListClanWarRooms returns active or open 5v5 Clan War match rooms.
func (m *Manager) ListClanWarRooms() []room.Summary {
	m.mu.RLock()
	out := make([]room.Summary, 0)
	for _, rm := range m.rooms {
		sum := rm.GetSummary()
		if sum.RoomType == room.TypeClanWar && (sum.State == room.StateWaiting || sum.State == room.StateActive) {
			out = append(out, sum)
		}
	}
	m.mu.RUnlock()
	sort.Slice(out, func(i, j int) bool {
		return out[i].CurrentPlayers > out[j].CurrentPlayers
	})
	return out
}

// ListAllRooms returns summaries of all currently live rooms (including private & duel rooms) for admin observability.
func (m *Manager) ListAllRooms() []room.Summary {
	m.mu.RLock()
	list := make([]room.Summary, 0, len(m.rooms))
	for _, rm := range m.rooms {
		list = append(list, rm.GetSummary())
	}
	m.mu.RUnlock()
	sort.Slice(list, func(i, j int) bool {
		if list[i].CurrentPlayers != list[j].CurrentPlayers {
			return list[i].CurrentPlayers > list[j].CurrentPlayers
		}
		return list[i].RoomID < list[j].RoomID
	})
	return list
}

// FindBusiestPublicRoomSummary returns the summary of the non-full free (public/casual) active room
// across ALL ponds that currently has the highest number of real players online (> 0).
func (m *Manager) FindBusiestPublicRoomSummary() *room.Summary {
	m.mu.RLock()
	defer m.mu.RUnlock()

	var best *room.Summary
	for _, rm := range m.rooms {
		sum := rm.GetSummary()
		if sum.RoomType != room.TypePublic && sum.RoomType != room.TypeCasual {
			continue
		}
		if sum.HasPassword || sum.CurrentPlayers <= 0 || sum.CurrentPlayers >= sum.MaxPlayers {
			continue
		}
		if sum.State != room.StateWaiting && sum.State != room.StateActive {
			continue
		}
		if best == nil ||
			sum.CurrentPlayers > best.CurrentPlayers ||
			(sum.CurrentPlayers == best.CurrentPlayers && sum.RoomType == room.TypePublic && best.RoomType != room.TypePublic) ||
			(sum.CurrentPlayers == best.CurrentPlayers && sum.RoomType == best.RoomType && sum.RoomID < best.RoomID) {
			cp := sum
			best = &cp
		}
	}
	return best
}

// AllocateBusiestPublicRoom routes players into whichever non-full free (public/casual) room
// across ALL ponds currently has the most real players, preventing cold-start fragmentation
// when only a few players are online. Falls back to creating/joining a public room at fallbackPondID.
func (m *Manager) AllocateBusiestPublicRoom(ctx context.Context, fallbackPondID string) (*room.Room, error) {
	if _, ok := SupportedPonds[fallbackPondID]; !ok {
		fallbackPondID = "pond_jakarta_lele"
	}

	m.mu.RLock()
	var best *room.Room
	var bestSum room.Summary
	for _, rm := range m.rooms {
		sum := rm.GetSummary()
		if sum.RoomType != room.TypePublic && sum.RoomType != room.TypeCasual {
			continue
		}
		if sum.HasPassword || sum.CurrentPlayers <= 0 || sum.CurrentPlayers >= sum.MaxPlayers {
			continue
		}
		if sum.State != room.StateWaiting && sum.State != room.StateActive {
			continue
		}
		if best == nil ||
			sum.CurrentPlayers > bestSum.CurrentPlayers ||
			(sum.CurrentPlayers == bestSum.CurrentPlayers && sum.RoomType == room.TypePublic && bestSum.RoomType != room.TypePublic) ||
			(sum.CurrentPlayers == bestSum.CurrentPlayers && sum.RoomType == bestSum.RoomType && sum.RoomID < bestSum.RoomID) {
			best = rm
			bestSum = sum
		}
	}
	m.mu.RUnlock()

	if best != nil {
		return best, nil
	}
	return m.AllocateQuickPlayRoom(ctx, fallbackPondID, room.TypePublic)
}

// JoinTarget resolves QuickPlay, direct room_id, invite_code, or reconnect resume, preventing duplicate occupancy across rooms.
func (m *Manager) JoinPlayerToRoom(
	ctx context.Context,
	mode string,
	pondID string,
	roomType room.RoomType,
	roomID string,
	inviteCode string,
	password string,
	req room.JoinRequest,
) (*room.Room, *room.JoinResult, error) {
	var target *room.Room
	var err error

	switch strings.ToLower(strings.TrimSpace(mode)) {
	case "code":
		code := strings.ToUpper(strings.TrimSpace(inviteCode))
		m.mu.RLock()
		rid := m.byInviteCode[code]
		target = m.rooms[rid]
		m.mu.RUnlock()
		if target == nil {
			return nil, nil, ErrInvalidInviteCode
		}
	case "direct":
		m.mu.RLock()
		target = m.rooms[strings.TrimSpace(roomID)]
		m.mu.RUnlock()
		if target == nil {
			return nil, nil, ErrRoomNotFound
		}
	case "busiest":
		if req.ResumeToken != "" {
			if prevID := m.ResumableRoomForPlayer(req.PlayerID); prevID != "" {
				if prevRm, ok := m.GetRoom(prevID); ok {
					target = prevRm
				}
			}
		}
		if target == nil {
			target, err = m.AllocateBusiestPublicRoom(ctx, pondID)
			if err != nil {
				return nil, nil, err
			}
		}
	default: // "quickplay" or empty
		// If player already has a resumable room and provided resume_token, route there first
		if req.ResumeToken != "" {
			if prevID := m.ResumableRoomForPlayer(req.PlayerID); prevID != "" {
				if prevRm, ok := m.GetRoom(prevID); ok {
					target = prevRm
				}
			}
		}
		if target == nil {
			target, err = m.AllocateQuickPlayRoom(ctx, pondID, roomType)
			if err != nil {
				return nil, nil, err
			}
		}
	}

	// Validate room password unless resuming an already-authenticated slot with ResumeToken
	if target.PasswordHash() != "" && req.ResumeToken == "" {
		provided := hashSecret(strings.TrimSpace(password))
		if subtle.ConstantTimeCompare([]byte(target.PasswordHash()), []byte(provided)) != 1 {
			return nil, nil, ErrWrongRoomPassword
		}
	}

	// Prevent duplicate occupancy across different rooms: evict previous room slot before entering a new room
	if prevRoomID := m.ResumableRoomForPlayer(req.PlayerID); prevRoomID != "" && prevRoomID != target.ID() {
		if prevRoom, ok := m.GetRoom(prevRoomID); ok {
			_ = prevRoom.Leave(ctx, req.PlayerID, "switched_room")
		}
		m.clearPlayerMapping(req.PlayerID, prevRoomID)
	}

	// Admit player into room BEFORE charging tournament ticket or persisting tournament_entries,
	// so full/closed rooms NEVER charge tickets or leave orphan entries!
	res, err := target.Join(ctx, req)
	if err != nil {
		return nil, nil, err
	}

	// Validate & collect tournament entry ticket only for newly admitted (non-reconnecting) entrants
	if target.Type() == room.TypeTournament && !res.Reconnected && req.ResumeToken == "" && m.store != nil {
		tID := target.TournamentID()
		if tID == "" {
			_ = target.Leave(ctx, req.PlayerID, "invalid_tournament")
			return nil, nil, errors.New("tournament room missing authoritative tournament UUID")
		}
		txRec, _, errFee := m.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         req.PlayerID,
			IdempotencyKey: "tourney_entry:" + tID + ":" + req.PlayerID,
			Currency:       database.CurrencyTicket,
			Delta:          -1,
			Reason:         "tournament_entry",
			ReferenceType:  "tournament",
			ReferenceID:    tID,
		})
		if errFee != nil {
			_ = target.Leave(ctx, req.PlayerID, "entry_fee_failed")
			return nil, nil, errFee
		}
		if errReg := m.store.RegisterTournamentEntry(ctx, tID, req.PlayerID, res.StationID, txRec.ID); errReg != nil {
			if m.logger != nil {
				m.logger.Error("register_tournament_entry_failed", "tournament_id", tID, "user_id", req.PlayerID, "error", errReg)
			}
			_ = target.Leave(ctx, req.PlayerID, "entry_persist_failed")
			if !txRec.IdempotentReplay {
				rCtx, cancelR := context.WithTimeout(context.Background(), 3*time.Second)
				_, _, errRef := m.store.ApplyCurrencyMutation(rCtx, database.CurrencyMutation{
					UserID:         req.PlayerID,
					IdempotencyKey: "tourney_entry_refund:" + tID + ":" + req.PlayerID,
					Currency:       database.CurrencyTicket,
					Delta:          1,
					Reason:         "tournament_entry_refund",
					ReferenceType:  "tournament",
					ReferenceID:    tID,
				})
				cancelR()
				if errRef != nil && m.logger != nil {
					m.logger.Error("tournament_entry_refund_failed", "tournament_id", tID, "user_id", req.PlayerID, "error", errRef)
				}
			}
			return nil, nil, fmt.Errorf("register tournament entry: %w", errReg)
		}
	}

	m.mu.Lock()
	m.playerRoom[req.PlayerID] = target.ID()
	m.mu.Unlock()

	_ = m.coord.SetPlayerPresence(ctx, req.PlayerID, target.ID(), 5*time.Minute)
	m.syncRoomToRedis(target)
	return target, res, nil
}

func (m *Manager) LeaveRoom(ctx context.Context, rm *room.Room, playerID string) error {
	if rm == nil {
		return nil
	}
	err := rm.Leave(ctx, playerID, "left")
	m.clearPlayerMapping(playerID, rm.ID())
	m.syncRoomToRedis(rm)
	return err
}

func (m *Manager) NotifyDisconnected(rm *room.Room, playerID string, sub player.PublicSnapshot, sessionID string) {
	if rm == nil {
		return
	}
	_ = sub
	rm.NotifyDisconnect(playerID, sessionID)
	m.syncRoomToRedis(rm)
}

func (m *Manager) SyncPlayerProfileInRoom(playerID string, prof *database.PlayerProfile) {
	rid := m.ResumableRoomForPlayer(playerID)
	if rid == "" {
		return
	}
	if rm, ok := m.GetRoom(rid); ok {
		rm.RefreshPlayerProfile(playerID, prof)
	}
}

func (m *Manager) NotifyPlayersBlocked(userA, userB string) {
	for _, pid := range []string{userA, userB} {
		if rid := m.ResumableRoomForPlayer(pid); rid != "" {
			if rm, ok := m.GetRoom(rid); ok {
				rm.RegisterBlockRelation(userA, userB)
			}
		}
	}
}

func newTournamentUUID() string {
	var b [16]byte
	_, _ = rand.Read(b[:])
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}

func (m *Manager) clearPlayerMapping(playerID, expectedRoomID string) {
	m.mu.Lock()
	if cur, ok := m.playerRoom[playerID]; ok && (expectedRoomID == "" || cur == expectedRoomID) {
		delete(m.playerRoom, playerID)
	}
	m.mu.Unlock()
	_ = m.coord.ClearPlayerPresence(context.Background(), playerID, expectedRoomID)
}

func (m *Manager) handleRoomClosed(roomID, inviteCode string, peak int) {
	m.mu.Lock()
	delete(m.rooms, roomID)
	if inviteCode != "" {
		delete(m.byInviteCode, inviteCode)
	}
	m.mu.Unlock()
	_ = m.coord.RemoveRoomRegistry(context.Background(), roomID)
	_ = m.store.RecordRoomEnd(context.Background(), roomID, peak, time.Now().UTC())
}

func (m *Manager) syncRoomToRedis(rm *room.Room) {
	if rm == nil || m.coord == nil {
		return
	}
	sum := rm.GetSummary()
	_ = m.coord.UpsertRoomRegistry(context.Background(), redis.RoomDirectoryEntry{
		RoomID:         sum.RoomID,
		PondID:         sum.PondID,
		RoomType:       string(sum.RoomType),
		State:          string(sum.State),
		CurrentPlayers: sum.CurrentPlayers,
		MaxPlayers:     sum.MaxPlayers,
		HasPassword:    sum.HasPassword,
		UpdatedAt:      time.Now().UTC(),
	}, 2*time.Minute)
}

func hashSecret(raw string) string {
	sum := sha256.Sum256([]byte(raw))
	return hex.EncodeToString(sum[:])
}

func randomAlphaNum(length int) string {
	const alphabet = "abcdefghjkmnpqrstuvwxyz23456789"
	buf := make([]byte, length)
	_, _ = rand.Read(buf)
	out := make([]byte, length)
	for i, b := range buf {
		out[i] = alphabet[int(b)%len(alphabet)]
	}
	return string(out)
}
