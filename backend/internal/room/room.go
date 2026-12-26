package room

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"log/slog"
	"math"
	mrand "math/rand"
	"sync/atomic"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/fishing"
	"galatama/backend/internal/inventory"
	"galatama/backend/internal/leaderboard"
	"galatama/backend/internal/player"
	"galatama/backend/internal/rules"
	"galatama/backend/internal/security"
	"galatama/backend/internal/tournament"
)

type RoomType string

const (
	TypePublic     RoomType = "public"
	TypePrivate    RoomType = "private"
	TypeTournament RoomType = "tournament"
	TypeCasual     RoomType = "casual"
)

type LifecycleState string

const (
	StateWaiting LifecycleState = "WAITING"
	StateActive  LifecycleState = "ACTIVE"
	StateEnding  LifecycleState = "ENDING"
	StateClosed  LifecycleState = "CLOSED"
)

var (
	ErrRoomFull          = errors.New("room has reached maximum player capacity")
	ErrRoomClosed        = errors.New("room is closed")
	ErrStationOccupied   = errors.New("fishing station is already occupied")
	ErrInvalidStation    = errors.New("invalid fishing station number")
	ErrNotInRoom         = errors.New("player is not in this room")
	ErrInvalidResume     = errors.New("invalid or expired reconnect resume token")
	ErrInvalidEmote      = errors.New("unknown emote id")
	ErrActionWhileSeated = errors.New("stand up from fishing station before walking")
)

var allowedEmotes = map[string]bool{
	"wave":   true,
	"cheer":  true,
	"sigh":   true,
	"trophy": true,
	"laugh":  true,
	"thumbs": true,
}

// Subscriber represents a single live WebSocket client attached to a room.
type Subscriber interface {
	SessionID() string
	PlayerID() string
	SendRaw(frame []byte) bool
}

// OutboundEnvelope matches the v1 wire protocol format without importing websocket (avoiding cyclic deps).
type OutboundEnvelope struct {
	Version  int    `json:"v"`
	Type     string `json:"type"`
	ReqID    string `json:"req_id,omitempty"`
	RoomID   string `json:"room_id,omitempty"`
	PlayerID string `json:"player_id,omitempty"`
	Seq      uint64 `json:"seq,omitempty"`
	TS       int64  `json:"ts"`
	Payload  any    `json:"payload"`
}

type PondConditions struct {
	Weather      string  `json:"weather"`
	WaterTempC   float64 `json:"water_temp_c"`
	Turbidity    float64 `json:"turbidity"`
	WindSpeedMPS float64 `json:"wind_speed_mps"`
	WindDirX     float64 `json:"wind_dir_x"`
	WindDirZ     float64 `json:"wind_dir_z"`
	FishActivity string  `json:"fish_activity"`
}

type TournamentConfig struct {
	TournamentID    string `json:"tournament_id"`
	Title           string `json:"title"`
	RankingMode     string `json:"ranking_mode"`
	DurationSeconds int    `json:"duration_seconds"`
	EntryTicketCost int    `json:"entry_ticket_cost"`
}

type Config struct {
	RoomID          string
	PondID          string
	RoomType        RoomType
	OwnerPlayerID   string
	InviteCode      string
	PasswordHash    string
	MaxPlayers      int
	TickRateHz      int
	ReconnectGrace  time.Duration
	BiteDelayScale  float64
	Store           database.Store
	BaitLookup      func(string) inventory.BaitPhysicsProfile
	Tournament      *TournamentConfig
	OnPlayerEvicted func(roomID, playerID string)
	OnRoomClosed    func(roomID string, peakPlayers int)
}

type Summary struct {
	RoomID         string         `json:"room_id"`
	PondID         string         `json:"pond_id"`
	RoomType       RoomType       `json:"room_type"`
	OwnerPlayerID  string         `json:"owner_player_id,omitempty"`
	InviteCode     string         `json:"invite_code,omitempty"`
	HasPassword    bool           `json:"has_password"`
	State          LifecycleState `json:"state"`
	CurrentPlayers int            `json:"current_players"`
	MaxPlayers     int            `json:"max_players"`
	Weather        string         `json:"weather"`
	RankingMode    string         `json:"ranking_mode"`
	RemainingSec   int            `json:"remaining_sec"`
}

type JoinRequest struct {
	PlayerID    string
	DisplayName string
	ClanTag     string
	VIPTier     int
	VIPActive   bool
	Appearance  player.Appearance
	Equipment   player.EquipmentConfig
	Subscriber  Subscriber
	ResumeToken string
}

type JoinResult struct {
	RoomSummary Summary
	StationID   int
	Transform   player.Transform
	ResumeToken string
	Reconnected bool
}

type MoveInput struct {
	PlayerID string
	Seq      uint64
	X        float64
	Y        float64
	Z        float64
	Yaw      float64
	Anim     string
	DT       float64
}

type PlayerMoveDelta struct {
	PlayerID     string              `json:"player_id"`
	X            float64             `json:"x"`
	Y            float64             `json:"y,omitempty"`
	Z            float64             `json:"z"`
	Yaw          float64             `json:"yaw"`
	AnimState    player.AnimState    `json:"anim"`
	StationID    int                 `json:"station_id,omitempty"`
	RodEquipped  bool                `json:"rod_equipped,omitempty"`
	FishingState player.FishingState `json:"fishing_state,omitempty"`
	AckSeq       uint64              `json:"ack_seq,omitempty"`
	Corrected    bool                `json:"corrected,omitempty"`
}

type memberSlot struct {
	data          *player.RoomPlayer
	sub           Subscriber
	dirtyMove     bool
	lastCorrected bool
}

// Room is an isolated single-goroutine authoritative actor managing up to 50 concurrent anglers.
type Room struct {
	cfg           Config
	logger        *slog.Logger
	auditor       *security.Auditor
	cmdCh         chan func()
	stopCh        chan struct{}
	closedFlag    atomic.Bool
	atomicSummary atomic.Value // stores Summary
	accessPtr     atomic.Value // stores *roomStateAccess (owned by actor loop)
	onBroadcast   func(bytesSent int, msgsSent int)
}

func NewRoom(cfg Config, logger *slog.Logger, auditor *security.Auditor, onBroadcast func(bytesSent, msgsSent int)) *Room {
	if cfg.MaxPlayers <= 0 || cfg.MaxPlayers > 50 {
		cfg.MaxPlayers = 50
	}
	if cfg.TickRateHz <= 0 {
		cfg.TickRateHz = 15
	}
	if cfg.ReconnectGrace <= 0 {
		cfg.ReconnectGrace = 60 * time.Second
	}
	r := &Room{
		cfg:         cfg,
		logger:      logger,
		auditor:     auditor,
		cmdCh:       make(chan func(), 1024),
		stopCh:      make(chan struct{}),
		onBroadcast: onBroadcast,
	}
	initState := StateActive
	remSec := 0
	rankMode := string(leaderboard.ModeHeaviestSingle)
	if cfg.RoomType == TypeTournament && cfg.Tournament != nil {
		remSec = cfg.Tournament.DurationSeconds
		if cfg.Tournament.RankingMode != "" {
			rankMode = cfg.Tournament.RankingMode
		}
	}
	if cfg.BiteDelayScale <= 0 {
		cfg.BiteDelayScale = 1.0
	}
	r.cfg = cfg
	r.atomicSummary.Store(Summary{
		RoomID:         cfg.RoomID,
		PondID:         cfg.PondID,
		RoomType:       cfg.RoomType,
		OwnerPlayerID:  cfg.OwnerPlayerID,
		InviteCode:     cfg.InviteCode,
		HasPassword:    cfg.PasswordHash != "",
		State:          initState,
		CurrentPlayers: 0,
		MaxPlayers:     cfg.MaxPlayers,
		Weather:        "clear",
		RankingMode:    rankMode,
		RemainingSec:   remSec,
	})
	return r
}

func (r *Room) ID() string          { return r.cfg.RoomID }
func (r *Room) PondID() string      { return r.cfg.PondID }
func (r *Room) Type() RoomType      { return r.cfg.RoomType }
func (r *Room) InviteCode() string  { return r.cfg.InviteCode }
func (r *Room) PasswordHash() string { return r.cfg.PasswordHash }

func (r *Room) GetSummary() Summary {
	return r.atomicSummary.Load().(Summary)
}

func (r *Room) Close() {
	if r.closedFlag.CompareAndSwap(false, true) {
		close(r.stopCh)
	}
}

// Run executes the isolated authoritative room loop until ctx is cancelled or Close() is called.
func (r *Room) Run(ctx context.Context) {
	tickInterval := time.Second / time.Duration(r.cfg.TickRateHz)
	simTicker := time.NewTicker(tickInterval)
	fishTicker := time.NewTicker(100 * time.Millisecond) // 10 Hz Fish AI & Fight solver
	houseTicker := time.NewTicker(1 * time.Second)
	defer simTicker.Stop()
	defer fishTicker.Stop()
	defer houseTicker.Stop()

	members := make(map[string]*memberSlot, r.cfg.MaxPlayers)
	encounters := make(map[string]*fishing.Encounter, r.cfg.MaxPlayers)
	var stations [player.MaxStationsPerPond + 1]string // 1-indexed station owner playerID

	rankMode := leaderboard.ModeHeaviestSingle
	if r.cfg.Tournament != nil && r.cfg.Tournament.RankingMode != "" {
		rankMode = leaderboard.RankingMode(r.cfg.Tournament.RankingMode)
	}
	board := leaderboard.NewBoard(rankMode)
	rng := mrand.New(mrand.NewSource(time.Now().UnixNano()))

	conditions := PondConditions{
		Weather:      "clear",
		WaterTempC:   27.5,
		Turbidity:    0.36,
		WindSpeedMPS: 1.8,
		WindDirX:     0.85,
		WindDirZ:     0.35,
		FishActivity: "active",
	}

	state := StateActive
	var eventSeq uint64
	peakPlayers := 0
	joinSpawnCounter := 0
	remainingSec := 0
	tournamentPaidOut := false
	if r.cfg.RoomType == TypeTournament && r.cfg.Tournament != nil {
		remainingSec = r.cfg.Tournament.DurationSeconds
	}

	updateSummary := func() {
		r.atomicSummary.Store(Summary{
			RoomID:         r.cfg.RoomID,
			PondID:         r.cfg.PondID,
			RoomType:       r.cfg.RoomType,
			OwnerPlayerID:  r.cfg.OwnerPlayerID,
			InviteCode:     r.cfg.InviteCode,
			HasPassword:    r.cfg.PasswordHash != "",
			State:          state,
			CurrentPlayers: len(members),
			MaxPlayers:     r.cfg.MaxPlayers,
			Weather:        conditions.Weather,
			RankingMode:    string(rankMode),
			RemainingSec:   remainingSec,
		})
	}

	broadcast := func(msgType string, payload any, excludePlayerID string) {
		eventSeq++
		env := OutboundEnvelope{
			Version: 1,
			Type:    msgType,
			RoomID:  r.cfg.RoomID,
			Seq:     eventSeq,
			TS:      time.Now().UnixMilli(),
			Payload: payload,
		}
		raw, err := json.Marshal(env)
		if err != nil {
			return
		}
		sentCount := 0
		for pid, slot := range members {
			if pid == excludePlayerID || !slot.data.Connected || slot.sub == nil {
				continue
			}
			if slot.sub.SendRaw(raw) {
				sentCount++
			}
		}
		if r.onBroadcast != nil && sentCount > 0 {
			r.onBroadcast(len(raw)*sentCount, sentCount)
		}
	}

	sendDirect := func(sub Subscriber, reqID, msgType string, payload any) {
		if sub == nil {
			return
		}
		env := OutboundEnvelope{
			Version: 1,
			Type:    msgType,
			ReqID:   reqID,
			RoomID:  r.cfg.RoomID,
			TS:      time.Now().UnixMilli(),
			Payload: payload,
		}
		raw, err := json.Marshal(env)
		if err != nil {
			return
		}
		if sub.SendRaw(raw) && r.onBroadcast != nil {
			r.onBroadcast(len(raw), 1)
		}
	}

	allocateFreeStation := func() int {
		for i := 1; i <= player.MaxStationsPerPond; i++ {
			if stations[i] == "" {
				return i
			}
		}
		return 0
	}

	evictMember := func(pid, reason string) {
		slot, ok := members[pid]
		if !ok {
			return
		}
		if st := slot.data.StationID; st >= 1 && st <= player.MaxStationsPerPond && stations[st] == pid {
			stations[st] = ""
		}
		delete(encounters, pid)
		delete(members, pid)
		updateSummary()
		broadcast("PLAYER_LEFT", map[string]any{
			"player_id": pid,
			"reason":    reason,
		}, pid)
		if r.cfg.OnPlayerEvicted != nil {
			r.cfg.OnPlayerEvicted(r.cfg.RoomID, pid)
		}
	}

	buildSnapshotPayload := func() map[string]any {
		plist := make([]player.PublicSnapshot, 0, len(members))
		for _, slot := range members {
			plist = append(plist, slot.data.Snapshot())
		}
		stationMap := make(map[int]string, len(members))
		for i := 1; i <= player.MaxStationsPerPond; i++ {
			if stations[i] != "" {
				stationMap[i] = stations[i]
			}
		}
		return map[string]any{
			"room":        r.GetSummary(),
			"rules":       rules.ForPond(r.cfg.PondID),
			"conditions":  conditions,
			"players":     plist,
			"stations":    stationMap,
			"leaderboard": board.Snapshot(),
		}
	}

	accObj := &roomStateAccess{
		members:              members,
		encounters:           encounters,
		stations:             &stations,
		conditions:           &conditions,
		board:                board,
		rng:                  rng,
		rankMode:             rankMode,
		state:                &state,
		peakPlayers:          &peakPlayers,
		joinSpawnCounter:     &joinSpawnCounter,
		updateSummary:        updateSummary,
		broadcast:            broadcast,
		sendDirect:           sendDirect,
		allocateFreeStation:  allocateFreeStation,
		evictMember:          evictMember,
		buildSnapshotPayload: buildSnapshotPayload,
	}

	// Expose closures to typed methods via command closures queued on r.cmdCh
	r.runLoop(ctx, simTicker, fishTicker, houseTicker, func() {
		// 15 Hz simulation & movement batch tick
		deltas := make([]PlayerMoveDelta, 0, 16)
		for _, slot := range members {
			if !slot.dirtyMove {
				continue
			}
			deltas = append(deltas, PlayerMoveDelta{
				PlayerID:     slot.data.PlayerID,
				X:            round3(slot.data.Transform.X),
				Y:            round3(slot.data.Transform.Y),
				Z:            round3(slot.data.Transform.Z),
				Yaw:          round3(slot.data.Transform.Yaw),
				AnimState:    slot.data.AnimState,
				StationID:    slot.data.StationID,
				RodEquipped:  slot.data.RodEquipped,
				FishingState: slot.data.FishingState,
				AckSeq:       slot.data.LastInputSeq,
				Corrected:    slot.lastCorrected,
			})
			slot.dirtyMove = false
			slot.lastCorrected = false
		}
		if len(deltas) > 0 {
			broadcast("PLAYER_MOVED", map[string]any{"players": deltas}, "")
		}
	}, func() {
		// 10 Hz authoritative Fish AI & Fight progression
		r.stepFishingEncounters(accObj, 0.100)
	}, func() {
		// 1 Hz housekeeping: disconnect grace timeouts & tournament timer
		now := time.Now()
		for pid, slot := range members {
			if !slot.data.Connected && now.Sub(slot.data.DisconnectedAt) >= r.cfg.ReconnectGrace {
				evictMember(pid, "reconnect_timeout")
			}
		}
		if r.cfg.RoomType == TypeTournament && state == StateActive && remainingSec > 0 {
			remainingSec--
			if remainingSec%5 == 0 || remainingSec <= 10 {
				broadcast("TOURNAMENT_STATE", map[string]any{
					"state":         state,
					"remaining_sec": remainingSec,
				}, "")
			}
			if remainingSec == 0 && !tournamentPaidOut {
				tournamentPaidOut = true
				state = StateEnding
				results := tournament.ComputeResultsAndPrizes(r.tournamentID(), board.Snapshot())
				r.distributeTournamentPrizes(ctx, results)
				broadcast("TOURNAMENT_STATE", map[string]any{
					"state":         state,
					"remaining_sec": 0,
					"results":       results,
				}, "")
			}
			updateSummary()
		}
	}, accObj)

	state = StateClosed
	updateSummary()
	if r.cfg.OnRoomClosed != nil {
		r.cfg.OnRoomClosed(r.cfg.RoomID, peakPlayers)
	}
}

type roomStateAccess struct {
	members              map[string]*memberSlot
	encounters           map[string]*fishing.Encounter
	stations             *[player.MaxStationsPerPond + 1]string
	conditions           *PondConditions
	board                *leaderboard.Board
	rng                  *mrand.Rand
	rankMode             leaderboard.RankingMode
	state                *LifecycleState
	peakPlayers          *int
	joinSpawnCounter     *int
	updateSummary        func()
	broadcast            func(msgType string, payload any, excludePlayerID string)
	sendDirect           func(sub Subscriber, reqID, msgType string, payload any)
	allocateFreeStation  func() int
	evictMember          func(pid, reason string)
	buildSnapshotPayload func() map[string]any
}

func (r *Room) runLoop(
	ctx context.Context,
	simTicker, fishTicker, houseTicker *time.Ticker,
	onSimTick func(),
	onFishTick func(),
	onHouseTick func(),
	acc *roomStateAccess,
) {
	r.accessPtr.Store(acc)
	for {
		select {
		case <-ctx.Done():
			return
		case <-r.stopCh:
			return
		case fn := <-r.cmdCh:
			fn()
		case <-simTicker.C:
			onSimTick()
		case <-fishTicker.C:
			onFishTick()
		case <-houseTicker.C:
			onHouseTick()
		}
	}
}

// accessPtr is read ONLY inside closures executed by the room actor goroutine.
func (r *Room) enqueue(ctx context.Context, fn func(acc *roomStateAccess)) error {
	if r.closedFlag.Load() {
		return ErrRoomClosed
	}
	done := make(chan struct{})
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-r.stopCh:
		return ErrRoomClosed
	case r.cmdCh <- func() {
		defer close(done)
		acc, _ := r.accessPtr.Load().(*roomStateAccess)
		if acc != nil {
			fn(acc)
		}
	}:
	}
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-r.stopCh:
		return ErrRoomClosed
	case <-done:
		return nil
	}
}

func (r *Room) enqueueAsync(fn func(acc *roomStateAccess)) {
	if r.closedFlag.Load() {
		return
	}
	select {
	case r.cmdCh <- func() {
		acc, _ := r.accessPtr.Load().(*roomStateAccess)
		if acc != nil {
			fn(acc)
		}
	}:
	default:
		// Drop non-critical frame under extreme queue saturation to preserve room stability
	}
}

func round3(v float64) float64 {
	return math.Round(v*1000) / 1000
}

func generateResumeToken() (raw string, hash string) {
	var buf [20]byte
	_, _ = rand.Read(buf[:])
	raw = hex.EncodeToString(buf[:])
	sum := sha256.Sum256([]byte(raw))
	hash = hex.EncodeToString(sum[:])
	return raw, hash
}

func verifyResumeToken(raw, expectedHash string) bool {
	if raw == "" || expectedHash == "" {
		return false
	}
	sum := sha256.Sum256([]byte(raw))
	got := hex.EncodeToString(sum[:])
	return subtle.ConstantTimeCompare([]byte(got), []byte(expectedHash)) == 1
}

