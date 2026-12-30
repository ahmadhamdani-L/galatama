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
	"galatama/backend/internal/fishai"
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
	TypeDuel       RoomType = "duel_1v1"
	TypeClanWar    RoomType = "clan_war_5v5"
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
	Weather         string  `json:"weather"`
	WeatherLabel    string  `json:"weather_label,omitempty"`
	TimeOfDay       string  `json:"time_of_day,omitempty"` // "day" | "dusk" | "night"
	TimeLabel       string  `json:"time_label,omitempty"`
	TemperatureC    float64 `json:"temperature_c,omitempty"`
	WaterTempC      float64 `json:"water_temp_c"`
	DissolvedOxygen float64 `json:"dissolved_oxygen,omitempty"`
	Turbidity       float64 `json:"turbidity"`
	WindSpeedMPS    float64 `json:"wind_speed_mps"`
	WindDirX        float64 `json:"wind_dir_x"`
	WindDirZ        float64 `json:"wind_dir_z"`
	PreferredAroma  string  `json:"preferred_aroma,omitempty"`
	FishActivity    string  `json:"fish_activity"`
}

type TournamentConfig struct {
	TournamentID     string `json:"tournament_id"`
	Title            string `json:"title"`
	RankingMode      string `json:"ranking_mode"`
	DurationSeconds  int    `json:"duration_seconds"`
	EntryTicketCost  int    `json:"entry_ticket_cost"`
	BracketMode      bool   `json:"bracket_mode,omitempty"`
	QualifierSeconds int    `json:"qualifier_seconds,omitempty"`
	FinalistCut      int    `json:"finalist_cut,omitempty"`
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
	HallOfFame      *leaderboard.HallOfFame
	BaitLookup      func(userID, baitID string) inventory.BaitPhysicsProfile
	Tournament      *TournamentConfig
	ClanWar         *ClanWarConfig
	OnValidCatch    func(playerID string, weightKg float64)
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
	TimeOfDay      string         `json:"time_of_day,omitempty"`
	RankingMode    string         `json:"ranking_mode"`
	RemainingSec   int            `json:"remaining_sec"`
	BracketMode    bool           `json:"bracket_mode,omitempty"`
	BracketStage   string         `json:"bracket_stage,omitempty"`
	ClanATag       string         `json:"clan_a_tag,omitempty"`
	ClanBTag       string         `json:"clan_b_tag,omitempty"`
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

// RuntimeMetrics exposes lock-free per-room simulation health & gameplay telemetry.
type RuntimeMetrics struct {
	ActiveEncounters int64   `json:"active_encounters"`
	ValidCatches     uint64  `json:"valid_catches"`
	FoulHooks        uint64  `json:"foul_hooks"`
	EscapesOrSnaps   uint64  `json:"escapes_or_snaps"`
	TickDelayAvgMs   float64 `json:"tick_delay_avg_ms"`
	TickDelayMaxMs   float64 `json:"tick_delay_max_ms"`
	MaxCmdQueueDepth int64   `json:"max_cmd_queue_depth"`
	DroppedCmds      uint64  `json:"dropped_cmds"`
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

	// Lock-free telemetry counters
	activeEncounters atomic.Int64
	validCatches     atomic.Uint64
	foulHooks        atomic.Uint64
	escapesOrSnaps   atomic.Uint64
	tickCount        atomic.Uint64
	tickDelaySumUs   atomic.Uint64
	tickDelayMaxUs   atomic.Uint64
	maxQueueDepth    atomic.Int64
	droppedCmds      atomic.Uint64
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
	if (cfg.RoomType == TypeTournament || cfg.RoomType == TypeDuel) && cfg.Tournament != nil {
		remSec = cfg.Tournament.DurationSeconds
		if cfg.Tournament.RankingMode != "" {
			rankMode = cfg.Tournament.RankingMode
		}
	} else if cfg.RoomType == TypeClanWar && cfg.ClanWar != nil {
		remSec = cfg.ClanWar.DurationSeconds
		if remSec <= 0 {
			remSec = 300
		}
		rankMode = string(leaderboard.ModeTotalWeight)
	}
	if cfg.BiteDelayScale <= 0 {
		cfg.BiteDelayScale = 1.0
	}
	r.cfg = cfg
	sum := Summary{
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
		TimeOfDay:      "day",
		RankingMode:    rankMode,
		RemainingSec:   remSec,
	}
	if cfg.Tournament != nil && cfg.Tournament.BracketMode {
		sum.BracketMode = true
		sum.BracketStage = "QUALIFIER"
	}
	if cfg.ClanWar != nil {
		sum.ClanATag = cfg.ClanWar.ClanATag
		sum.ClanBTag = cfg.ClanWar.ClanBTag
	}
	r.atomicSummary.Store(sum)
	return r
}

func (r *Room) ID() string           { return r.cfg.RoomID }
func (r *Room) PondID() string       { return r.cfg.PondID }
func (r *Room) Type() RoomType       { return r.cfg.RoomType }
func (r *Room) TournamentID() string { return r.tournamentID() }
func (r *Room) InviteCode() string   { return r.cfg.InviteCode }
func (r *Room) PasswordHash() string { return r.cfg.PasswordHash }

func (r *Room) GetSummary() Summary {
	return r.atomicSummary.Load().(Summary)
}

func (r *Room) GetRuntimeMetrics() RuntimeMetrics {
	tc := r.tickCount.Load()
	avgMs := 0.0
	if tc > 0 {
		avgMs = float64(r.tickDelaySumUs.Load()) / float64(tc) / 1000.0
	}
	return RuntimeMetrics{
		ActiveEncounters: r.activeEncounters.Load(),
		ValidCatches:     r.validCatches.Load(),
		FoulHooks:        r.foulHooks.Load(),
		EscapesOrSnaps:   r.escapesOrSnaps.Load(),
		TickDelayAvgMs:   math.Round(avgMs*1000) / 1000,
		TickDelayMaxMs:   math.Round((float64(r.tickDelayMaxUs.Load())/1000.0)*1000) / 1000,
		MaxCmdQueueDepth: r.maxQueueDepth.Load(),
		DroppedCmds:      r.droppedCmds.Load(),
	}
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
	blocked := make(map[string]map[string]bool)
	var stations [player.MaxStationsPerPond + 1]string // 1-indexed station owner playerID

	rankMode := leaderboard.ModeHeaviestSingle
	if r.cfg.Tournament != nil && r.cfg.Tournament.RankingMode != "" {
		rankMode = leaderboard.RankingMode(r.cfg.Tournament.RankingMode)
	}
	board := leaderboard.NewBoard(rankMode)
	rng := mrand.New(mrand.NewSource(time.Now().UnixNano()))

	conditions := PondConditions{
		Weather:         "clear",
		WeatherLabel:    "Cerah Terik",
		TimeOfDay:       "day",
		TimeLabel:       "Siang Galatama",
		TemperatureC:    30.2,
		WaterTempC:      28.8,
		DissolvedOxygen: 6.4,
		Turbidity:       0.36,
		WindSpeedMPS:    1.8,
		WindDirX:        0.85,
		WindDirZ:        0.35,
		PreferredAroma:  "Gurih Manis",
		FishActivity:    "active",
	}
	hotspots := fishai.NewDefaultPondHotspots(rng)
	aromaCasts := make(map[string]int)
	totalRoomCasts := 0
	weatherTickSec := 0
	weatherIdx := 0

	state := StateActive
	var eventSeq uint64
	peakPlayers := 0
	joinSpawnCounter := 0
	remainingSec := 0
	endingSec := 0
	tournamentPaidOut := false
	clanWar := newClanWarState(r.cfg.ClanWar)
	bracket := newBracketState(r.cfg.Tournament)
	isTimedTourn := (r.cfg.RoomType == TypeTournament || r.cfg.RoomType == TypeDuel)
	if isTimedTourn && r.cfg.Tournament != nil {
		if bracket != nil && bracket.Enabled {
			remainingSec = bracket.QualifierSec
		} else {
			remainingSec = r.cfg.Tournament.DurationSeconds
		}
	} else if r.cfg.RoomType == TypeClanWar && clanWar != nil {
		remainingSec = clanWar.RemainingSec
		rankMode = leaderboard.ModeTotalWeight
	}

	updateSummary := func() {
		sum := Summary{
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
			TimeOfDay:      conditions.TimeOfDay,
			RankingMode:    string(rankMode),
			RemainingSec:   remainingSec,
		}
		if bracket != nil && bracket.Enabled {
			sum.BracketMode = true
			sum.BracketStage = bracket.Stage
		}
		if clanWar != nil {
			sum.ClanATag = clanWar.ClanATag
			sum.ClanBTag = clanWar.ClanBTag
		}
		r.atomicSummary.Store(sum)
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
		delete(blocked, pid)
		for _, peerMap := range blocked {
			delete(peerMap, pid)
		}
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
		var records []leaderboard.PondRecordEntry
		if r.cfg.HallOfFame != nil {
			records = r.cfg.HallOfFame.ListRecords()
		}
		snapPayload := map[string]any{
			"room":          r.GetSummary(),
			"rules":         rules.ForPond(r.cfg.PondID),
			"conditions":    conditions,
			"surface_clues": hotspots,
			"players":       plist,
			"stations":      stationMap,
			"leaderboard":   board.Snapshot(),
			"categories":    board.CategoriesSnapshot(),
			"pond_records":  records,
		}
		if clanWar != nil {
			clanWar.recountTeams(members)
			clanWar.RemainingSec = remainingSec
			snapPayload["clan_war"] = *clanWar
		}
		if bracket != nil && bracket.Enabled {
			fids := make([]string, 0, len(bracket.FinalistIDs))
			for id := range bracket.FinalistIDs {
				fids = append(fids, id)
			}
			snapPayload["bracket"] = map[string]any{
				"enabled":      true,
				"stage":        bracket.Stage,
				"finalist_cut": bracket.FinalistCut,
				"finalist_ids": fids,
			}
		}
		return snapPayload
	}

	accObj := &roomStateAccess{
		members:              members,
		encounters:           encounters,
		blocked:              blocked,
		stations:             &stations,
		conditions:           &conditions,
		hotspots:             &hotspots,
		aromaCasts:           aromaCasts,
		totalRoomCasts:       &totalRoomCasts,
		board:                board,
		rng:                  rng,
		rankMode:             rankMode,
		state:                &state,
		peakPlayers:          &peakPlayers,
		joinSpawnCounter:     &joinSpawnCounter,
		clanWar:              clanWar,
		bracket:              bracket,
		updateSummary:        updateSummary,
		broadcast:            broadcast,
		sendDirect:           sendDirect,
		allocateFreeStation:  allocateFreeStation,
		evictMember:          evictMember,
		buildSnapshotPayload: buildSnapshotPayload,
	}

	// Expose closures to typed methods via command closures queued on r.cmdCh
	r.runLoop(ctx, simTicker, fishTicker, houseTicker, func() {
		// 15 Hz simulation & movement batch tick (compact 1 cm precision & omitted idle defaults)
		deltas := make([]PlayerMoveDelta, 0, 16)
		for _, slot := range members {
			if !slot.dirtyMove {
				continue
			}
			fState := slot.data.FishingState
			if fState == player.FishingIdle {
				fState = ""
			}
			var ackSeq uint64
			if slot.lastCorrected {
				ackSeq = slot.data.LastInputSeq
			}
			deltas = append(deltas, PlayerMoveDelta{
				PlayerID:     slot.data.PlayerID,
				X:            round2(slot.data.Transform.X),
				Y:            round2(slot.data.Transform.Y),
				Z:            round2(slot.data.Transform.Z),
				Yaw:          round2(slot.data.Transform.Yaw),
				AnimState:    slot.data.AnimState,
				StationID:    slot.data.StationID,
				RodEquipped:  slot.data.RodEquipped,
				FishingState: fState,
				AckSeq:       ackSeq,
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
		// 1 Hz housekeeping: disconnect grace timeouts, dynamic pond hotspots, weather cycle & tournament timer
		now := time.Now()
		for pid, slot := range members {
			if !slot.data.Connected && now.Sub(slot.data.DisconnectedAt) >= r.cfg.ReconnectGrace {
				evictMember(pid, "reconnect_timeout")
			}
		}

		// Step dynamic fish micro-hotspots ("blukutuk" & "klepek" surface clues) & weather transitions
		fishai.StepPondHotspots(hotspots, conditions.Weather, 1.0, rng)
		weatherTickSec++
		weatherChanged := false
		if weatherTickSec%42 == 0 {
			weatherIdx = (weatherIdx + 1) % 3
			weatherChanged = true
			switch weatherIdx {
			case 0:
				conditions.Weather = "clear"
				conditions.WeatherLabel = "Cerah Terik"
				conditions.WaterTempC = 29.1
				conditions.TemperatureC = 30.4
				conditions.DissolvedOxygen = 6.2
				conditions.Turbidity = 0.35
				conditions.WindSpeedMPS = 1.6
				conditions.PreferredAroma = "Gurih Manis"
			case 1:
				conditions.Weather = "overcast"
				conditions.WeatherLabel = "Mendung Teduh"
				conditions.WaterTempC = 27.3
				conditions.TemperatureC = 28.1
				conditions.DissolvedOxygen = 7.1
				conditions.Turbidity = 0.44
				conditions.WindSpeedMPS = 2.5
				conditions.PreferredAroma = "Gurih Standar"
			case 2:
				conditions.Weather = "light_rain"
				conditions.WeatherLabel = "Hujan Rintik"
				conditions.WaterTempC = 25.8
				conditions.TemperatureC = 25.5
				conditions.DissolvedOxygen = 7.8
				conditions.Turbidity = 0.56
				conditions.WindSpeedMPS = 3.1
				conditions.PreferredAroma = "Amis Gurih Tajam"
			}
			// Natural day -> dusk -> night progression every 2 weather shifts
			if weatherTickSec%84 == 0 {
				switch conditions.TimeOfDay {
				case "day":
					conditions.TimeOfDay = "dusk"
					conditions.TimeLabel = "Sore Senja"
				case "dusk":
					conditions.TimeOfDay = "night"
					conditions.TimeLabel = "Malam Galatama (Starlight)"
					conditions.TemperatureC = math.Min(conditions.TemperatureC, 24.8)
				default:
					conditions.TimeOfDay = "day"
					conditions.TimeLabel = "Siang Galatama"
				}
			}
			// Decay aroma saturation slightly when weather shifts
			for k, v := range aromaCasts {
				aromaCasts[k] = v / 2
			}
			totalRoomCasts = totalRoomCasts / 2
			updateSummary()
		}
		if len(members) > 0 && (weatherChanged || weatherTickSec%7 == 0) {
			broadcast("POND_ATMOSPHERE", map[string]any{
				"conditions":      conditions,
				"surface_clues":   hotspots,
				"weather_changed": weatherChanged,
			}, "")
		}
		// Periodic Dynamic Pond Drama: "Tebar Indukan / Feeding Frenzy" every 150s for 45s!
		if len(members) > 0 {
			frenzyPhase := weatherTickSec % 150
			if frenzyPhase == 90 {
				conditions.FishActivity = "frenzy"
				// Gently accelerate waiting encounters during frenzy so players feel the sudden feeding rush!
				for _, enc := range encounters {
					if enc != nil && enc.ResultState == "active" && enc.HookedAt.IsZero() {
						rem := enc.BiteAt.Sub(now)
						if rem > 1500*time.Millisecond {
							enc.BiteAt = now.Add(time.Duration(float64(rem) * 0.68))
							enc.BiteExpiresAt = enc.BiteAt.Add(2200 * time.Millisecond)
						}
					}
				}
				broadcast("POND_EVENT", map[string]any{
					"event":        "feeding_frenzy",
					"duration_sec": 45,
					"title":        "TEBAR INDUKAN • JAM MAKAN IKAN!",
					"subtitle":     "Ikan sedang sangat aktif menyambar selama 45 detik!",
				}, "")
			} else if frenzyPhase == 135 && conditions.FishActivity == "frenzy" {
				conditions.FishActivity = "active"
			}
		}
		isTimedMatch := r.cfg.RoomType == TypeTournament || r.cfg.RoomType == TypeDuel
		if isTimedMatch && state == StateActive && remainingSec > 0 {
			remainingSec--
			if r.cfg.RoomType == TypeTournament && remainingSec == 120 && len(members) > 0 {
				broadcast("POND_EVENT", map[string]any{
					"event":        "last_two_minutes",
					"duration_sec": 12,
					"title":        "2 MENIT TERAKHIR — LAST CALL!",
					"subtitle":     "Kejar rekor Induk C1–C3 & Total Wilayah sebelum peluit akhir!",
				}, "")
			} else if r.cfg.RoomType == TypeDuel && remainingSec == 30 && len(members) > 0 {
				broadcast("POND_EVENT", map[string]any{
					"event":        "duel_final_sprint",
					"duration_sec": 10,
					"title":        "30 DETIK TERAKHIR DUEL 1v1!",
					"subtitle":     "Kesempatan terakhir menyalip berat ikan lawan!",
				}, "")
			}
			participants := peakPlayers
			if len(members) > participants {
				participants = len(members)
			}
			tier := tournament.ResolvePrizeTier(participants)
			if remainingSec%5 == 0 || remainingSec <= 10 {
				tPayload := map[string]any{
					"state":             state,
					"remaining_sec":     remainingSec,
					"participant_count": tier.ParticipantCount,
					"prize_tier":        tier.Tier,
					"prize_tier_label":  tier.Label,
				}
				if bracket != nil && bracket.Enabled {
					tPayload["bracket_mode"] = true
					tPayload["stage"] = bracket.Stage
					tPayload["finalist_cut"] = bracket.FinalistCut
				}
				broadcast("TOURNAMENT_STATE", tPayload, "")
			}
			// Stage 1 (QUALIFIER) -> Stage 2 (FINAL) transition for Multi-Stage Bracket Tournaments!
			if remainingSec == 0 && bracket != nil && bracket.Enabled && bracket.Stage == "QUALIFIER" {
				finalistIDs, eliminatedIDs, qualBoard := bracket.advanceQualifierToFinal(board, members)
				for _, epid := range eliminatedIDs {
					if _, activeEnc := encounters[epid]; activeEnc {
						delete(encounters, epid)
						if eslot, ok := members[epid]; ok {
							eslot.data.HasActiveBobber = false
							eslot.data.FishingState = player.FishingSeated
						}
						broadcast("LINE_CLEARED", map[string]any{
							"player_id": epid,
							"reason":    "qualifier_eliminated",
						}, "")
					}
				}
				remainingSec = bracket.FinalSec
				broadcast("TOURNAMENT_STAGE_UPDATE", map[string]any{
					"stage":             "FINAL",
					"remaining_sec":     remainingSec,
					"finalist_ids":      finalistIDs,
					"eliminated_ids":    eliminatedIDs,
					"qualifier_results": qualBoard,
				}, "")
				broadcast("LEADERBOARD_UPDATE", map[string]any{
					"ranking_mode": string(rankMode),
					"entries":      board.Snapshot(),
					"categories":   board.CategoriesSnapshot(),
				}, "")
				updateSummary()
			} else if remainingSec == 0 && !tournamentPaidOut {
				tournamentPaidOut = true
				state = StateEnding
				snap := board.Snapshot()
				if len(snap) > participants {
					participants = len(snap)
				}
				finalTier := tournament.ResolvePrizeTier(participants)
				results := tournament.ComputeResultsAndPrizesForEntrants(r.tournamentID(), snap, participants)
				r.distributeTournamentPrizes(ctx, results)
				endPayload := map[string]any{
					"state":             state,
					"remaining_sec":     0,
					"participant_count": finalTier.ParticipantCount,
					"prize_tier":        finalTier.Tier,
					"prize_tier_label":  finalTier.Label,
					"results":           results,
					"categories":        board.CategoriesSnapshot(),
				}
				if bracket != nil && bracket.Enabled {
					bracket.Stage = "COMPLETED"
					dual := board.DualAwardsSnapshot()
					r.awardDualBracketBonus(ctx, dual)
					endPayload["bracket_mode"] = true
					endPayload["stage"] = "COMPLETED"
					endPayload["dual_awards"] = dual
				}
				broadcast("TOURNAMENT_STATE", endPayload, "")
				if len(members) == 0 {
					updateSummary()
					r.Close()
					return
				}
			}
			updateSummary()
		} else if isTimedMatch && state == StateEnding {
			endingSec++
			if len(members) == 0 || endingSec >= 15 {
				r.Close()
				return
			}
		} else if r.cfg.RoomType == TypeClanWar && clanWar != nil && state == StateActive && remainingSec > 0 {
			remainingSec--
			clanWar.RemainingSec = remainingSec
			clanWar.recountTeams(members)
			if remainingSec%5 == 0 || remainingSec <= 10 {
				broadcast("CLAN_WAR_STATE", *clanWar, "")
			}
			if remainingSec == 0 && !tournamentPaidOut {
				tournamentPaidOut = true
				state = StateEnding
				clanWar.State = StateEnding
				r.distributeClanWarPrizes(ctx, clanWar, members)
				broadcast("CLAN_WAR_STATE", *clanWar, "")
				if len(members) == 0 {
					updateSummary()
					r.Close()
					return
				}
			}
			updateSummary()
		} else if r.cfg.RoomType == TypeClanWar && state == StateEnding {
			endingSec++
			if len(members) == 0 || endingSec >= 15 {
				r.Close()
				return
			}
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
	blocked              map[string]map[string]bool
	stations             *[player.MaxStationsPerPond + 1]string
	conditions           *PondConditions
	hotspots             *[]fishai.PondHotspot
	aromaCasts           map[string]int
	totalRoomCasts       *int
	board                *leaderboard.Board
	rng                  *mrand.Rand
	rankMode             leaderboard.RankingMode
	state                *LifecycleState
	peakPlayers          *int
	joinSpawnCounter     *int
	clanWar              *ClanWarState
	bracket              *BracketState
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
	tickInterval := time.Second / time.Duration(r.cfg.TickRateHz)
	lastSimTick := time.Now()
	for {
		select {
		case <-ctx.Done():
			return
		case <-r.stopCh:
			return
		case fn := <-r.cmdCh:
			fn()
		case nowTick := <-simTicker.C:
			delay := nowTick.Sub(lastSimTick) - tickInterval
			lastSimTick = nowTick
			if delay < 0 {
				delay = 0
			}
			delayUs := uint64(delay.Microseconds())
			r.tickCount.Add(1)
			r.tickDelaySumUs.Add(delayUs)
			for {
				prevMax := r.tickDelayMaxUs.Load()
				if delayUs <= prevMax || r.tickDelayMaxUs.CompareAndSwap(prevMax, delayUs) {
					break
				}
			}
			r.activeEncounters.Store(int64(len(acc.encounters)))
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
		qlen := int64(len(r.cmdCh))
		for {
			prev := r.maxQueueDepth.Load()
			if qlen <= prev || r.maxQueueDepth.CompareAndSwap(prev, qlen) {
				break
			}
		}
	default:
		// Drop non-critical frame under extreme queue saturation to preserve room stability
		r.droppedCmds.Add(1)
	}
}

func (acc *roomStateAccess) addBlockEdge(userA, userB string) {
	if userA == "" || userB == "" || userA == userB {
		return
	}
	if acc.blocked[userA] == nil {
		acc.blocked[userA] = make(map[string]bool)
	}
	if acc.blocked[userB] == nil {
		acc.blocked[userB] = make(map[string]bool)
	}
	acc.blocked[userA][userB] = true
	acc.blocked[userB][userA] = true
}

func (acc *roomStateAccess) isBlocked(userA, userB string) bool {
	if m, ok := acc.blocked[userA]; ok && m[userB] {
		return true
	}
	if m, ok := acc.blocked[userB]; ok && m[userA] {
		return true
	}
	return false
}

func round2(v float64) float64 {
	return math.Round(v*100) / 100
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
