package room

import (
	"context"
	"encoding/json"
	"log/slog"
	"sync"
	"testing"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/inventory"
	"galatama/backend/internal/leaderboard"
	"galatama/backend/internal/player"
	"galatama/backend/internal/security"
)

type fakeSub struct {
	sessID   string
	playerID string
	mu       sync.Mutex
	frames   []OutboundEnvelope
}

func (f *fakeSub) SessionID() string { return f.sessID }
func (f *fakeSub) PlayerID() string  { return f.playerID }
func (f *fakeSub) SendRaw(raw []byte) bool {
	var env OutboundEnvelope
	if err := json.Unmarshal(raw, &env); err == nil {
		f.mu.Lock()
		f.frames = append(f.frames, env)
		f.mu.Unlock()
	}
	return true
}

func (f *fakeSub) waitForType(t *testing.T, msgType string, timeout time.Duration) OutboundEnvelope {
	t.Helper()
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		f.mu.Lock()
		for _, env := range f.frames {
			if env.Type == msgType {
				f.mu.Unlock()
				return env
			}
		}
		f.mu.Unlock()
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("timed out waiting for frame type %q for player %s", msgType, f.playerID)
	return OutboundEnvelope{}
}

func (f *fakeSub) countType(msgType string) int {
	f.mu.Lock()
	defer f.mu.Unlock()
	n := 0
	for _, env := range f.frames {
		if env.Type == msgType {
			n++
		}
	}
	return n
}

func newTestRoom(t *testing.T, cfg Config) (*Room, context.CancelFunc) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	if cfg.RoomID == "" {
		cfg.RoomID = "rm_unit_test"
	}
	if cfg.PondID == "" {
		cfg.PondID = "pond_subang"
	}
	if cfg.RoomType == "" {
		cfg.RoomType = TypePublic
	}
	if cfg.TickRateHz == 0 {
		cfg.TickRateHz = 20
	}
	if cfg.ReconnectGrace == 0 {
		cfg.ReconnectGrace = 2 * time.Second
	}
	if cfg.BiteDelayScale == 0 {
		cfg.BiteDelayScale = 0.02
	}
	if cfg.Store == nil {
		cfg.Store = database.NewMemoryStore()
	}
	if cfg.HallOfFame == nil {
		cfg.HallOfFame = leaderboard.NewHallOfFame()
	}
	if cfg.BaitLookup == nil {
		cfg.BaitLookup = func(_, _ string) inventory.BaitPhysicsProfile {
			return inventory.BaitPhysicsProfile{
				TextureClass:      "pellet_texture",
				QualityTier:       "good",
				Firmness:          0.75,
				Stickiness:        0.70,
				WaterStabilitySec: 120.0,
				SpeciesAffinity: map[string]float64{
					"lele_master":    0.85,
					"ikan_mas_babon": 0.85,
				},
			}
		}
	}
	rm := NewRoom(cfg, slog.Default(), security.NewAuditor(slog.Default(), 100), nil)
	go rm.Run(ctx)
	t.Cleanup(func() {
		rm.Close()
		cancel()
	})
	return rm, cancel
}

func TestRoomJoinCapacityDuelAndReconnect(t *testing.T) {
	rm, _ := newTestRoom(t, Config{
		RoomID:     "rm_duel_1",
		PondID:     "pond_jakarta_lele",
		RoomType:   TypeDuel,
		MaxPlayers: 2,
	})

	subA := &fakeSub{sessID: "sA1", playerID: "pA"}
	subB := &fakeSub{sessID: "sB1", playerID: "pB"}
	subC := &fakeSub{sessID: "sC1", playerID: "pC"}

	ctx := context.Background()
	resA, err := rm.Join(ctx, JoinRequest{PlayerID: "pA", DisplayName: "AnglerA", Subscriber: subA})
	if err != nil {
		t.Fatalf("Join pA: %v", err)
	}
	if resA.Reconnected || resA.ResumeToken == "" {
		t.Fatalf("expected fresh join with resume token, got %+v", resA)
	}

	if _, err := rm.Join(ctx, JoinRequest{PlayerID: "pB", DisplayName: "AnglerB", Subscriber: subB}); err != nil {
		t.Fatalf("Join pB: %v", err)
	}

	// 3rd player must be rejected because duel_1v1 max_players=2
	if _, err := rm.Join(ctx, JoinRequest{PlayerID: "pC", DisplayName: "AnglerC", Subscriber: subC}); err != ErrRoomFull {
		t.Fatalf("expected ErrRoomFull on 3rd player, got %v", err)
	}

	// Disconnect pA and verify invalid resume token is rejected, valid resume token succeeds
	rm.NotifyDisconnect("pA", "sA1")
	subB.waitForType(t, "PLAYER_LEFT", time.Second)

	subA2 := &fakeSub{sessID: "sA2", playerID: "pA"}
	if _, err := rm.Join(ctx, JoinRequest{PlayerID: "pA", DisplayName: "AnglerA", Subscriber: subA2, ResumeToken: "wrong-token"}); err != ErrInvalidResume {
		t.Fatalf("expected ErrInvalidResume, got %v", err)
	}
	resRec, err := rm.Join(ctx, JoinRequest{PlayerID: "pA", DisplayName: "AnglerA", Subscriber: subA2, ResumeToken: resA.ResumeToken})
	if err != nil || !resRec.Reconnected {
		t.Fatalf("expected clean reconnect, got res=%+v err=%v", resRec, err)
	}

	sum := rm.GetSummary()
	if sum.CurrentPlayers != 2 || sum.RoomType != TypeDuel || sum.MaxPlayers != 2 {
		t.Fatalf("unexpected duel room summary: %+v", sum)
	}
}

func TestRoomStationOccupancyMoveAndChatBlock(t *testing.T) {
	store := database.NewMemoryStore()
	rm, _ := newTestRoom(t, Config{Store: store})

	subA := &fakeSub{sessID: "sA", playerID: "pA"}
	subB := &fakeSub{sessID: "sB", playerID: "pB"}
	ctx := context.Background()
	_, err := rm.Join(ctx, JoinRequest{PlayerID: "pA", DisplayName: "Budi", Subscriber: subA})
	if err != nil {
		t.Fatalf("join A: %v", err)
	}
	_, err = rm.Join(ctx, JoinRequest{PlayerID: "pB", DisplayName: "Siti", Subscriber: subB})
	if err != nil {
		t.Fatalf("join B: %v", err)
	}

	// Sit at station 13
	rm.HandleStationAction("pA", "req_sit", "sit", 13)
	env := subA.waitForType(t, "STATION_UPDATED", time.Second)
	if env.Payload == nil {
		t.Fatalf("expected STATION_UPDATED payload")
	}

	// pB trying to sit on occupied station 13 must receive ERROR
	rm.HandleStationAction("pB", "req_sit_conflict", "sit", 13)
	subB.waitForType(t, "ERROR", time.Second)

	// pA moving while seated must receive ERR_SEATED_AT_STATION
	rm.HandleMove(MoveInput{PlayerID: "pA", Seq: 1, X: 2.0, Z: -14.0, DT: 0.05}, "req_mv")
	subA.waitForType(t, "ERROR", time.Second)

	// pB uses random draw lapak
	rm.HandleStationAction("pB", "req_draw", "draw", 0)
	subB.waitForType(t, "STATION_UPDATED", time.Second)

	// Chat broadcast works before block, then is filtered after RegisterBlockRelation
	rm.HandleRoomChat("pA", "chat1", "Halo semua lapak!")
	subB.waitForType(t, "CHAT_RECEIVED", time.Second)
	beforeCount := subB.countType("CHAT_RECEIVED")

	rm.RegisterBlockRelation("pA", "pB")
	rm.HandleRoomChat("pA", "chat2", "Pesan setelah diblokir")
	time.Sleep(80 * time.Millisecond)
	if afterCount := subB.countType("CHAT_RECEIVED"); afterCount != beforeCount {
		t.Fatalf("expected blocked peer not to receive chat, before=%d after=%d", beforeCount, afterCount)
	}

	// Emote validation
	rm.HandleEmote("pA", "em1", "cheer")
	subB.waitForType(t, "PLAYER_EMOTED", time.Second)
}

func TestRoomFishingFlowBaitCastBiteHookAndSnapshot(t *testing.T) {
	store := database.NewMemoryStore()
	u, _, _, err := store.CreateGuestUser(context.Background(), "pFish", "dev_fish_1", "hash", "PemancingTest", "ref")
	if err != nil {
		t.Fatalf("create guest: %v", err)
	}
	rm, _ := newTestRoom(t, Config{
		Store:          store,
		PondID:         "pond_subang",
		BiteDelayScale: 0.01,
	})

	sub := &fakeSub{sessID: "sFish", playerID: u.ID}
	_, err = rm.Join(context.Background(), JoinRequest{
		PlayerID:    u.ID,
		DisplayName: "PemancingTest",
		Equipment: player.EquipmentConfig{
			RodID:  "rod_bamboo_starter",
			ReelID: "reel_spin_1000",
			LineID: "line_mono_6lb",
			HookID: "hook_carbon_s6",
			BaitID: "bait_pelet_standar",
		},
		Subscriber: sub,
	})
	if err != nil {
		t.Fatalf("join: %v", err)
	}

	rm.RequestSnapshot(u.ID, "snap1")
	sub.waitForType(t, "ROOM_SNAPSHOT", time.Second)

	rm.HandleStationAction(u.ID, "sit1", "sit", 12)
	sub.waitForType(t, "STATION_UPDATED", time.Second)

	// Chum + attach bait + cast
	rm.HandleChumRequest(u.ID, "chum1", 0.55, 0.0, 1.0)
	sub.waitForType(t, "CHUM_ACCEPTED", time.Second)

	rm.HandleAttachBait(u.ID, "bait1", "bait_pelet_standar", "medium")
	sub.waitForType(t, "BAIT_ATTACHED", time.Second)

	rm.HandleCastRequestFull(u.ID, "cast1", 0.65, 0.0, 1.0, 12.0, 42.0, false, "float", "mid")
	castEnv := sub.waitForType(t, "CAST_ACCEPTED", time.Second)
	castMap, _ := castEnv.Payload.(map[string]any)
	encID, _ := castMap["encounter_id"].(string)

	// Wait for fast-scaled bite event, then strike!
	sub.waitForType(t, "BITE_EVENT", 5*time.Second)
	rm.HandleHookRequest(u.ID, "hook1", encID)
	sub.waitForType(t, "HOOK_RESULT", 2*time.Second)

	// Verify runtime metrics reflect active simulation
	metrics := rm.GetRuntimeMetrics()
	if metrics.TickDelayMaxMs < 0 {
		t.Fatalf("invalid tick delay metric: %+v", metrics)
	}
}
