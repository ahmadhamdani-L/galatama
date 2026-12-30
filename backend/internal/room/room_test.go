package room

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"sync"
	"testing"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/player"
	"galatama/backend/internal/security"
)

type captureSub struct {
	mu     sync.Mutex
	sid    string
	pid    string
	frames []OutboundEnvelope
}

func (c *captureSub) SessionID() string { return c.sid }
func (c *captureSub) PlayerID() string  { return c.pid }
func (c *captureSub) SendRaw(frame []byte) bool {
	var env OutboundEnvelope
	if err := json.Unmarshal(frame, &env); err == nil {
		c.mu.Lock()
		c.frames = append(c.frames, env)
		c.mu.Unlock()
	}
	return true
}

func (c *captureSub) waitForType(t *testing.T, msgType string, timeout time.Duration) OutboundEnvelope {
	t.Helper()
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		c.mu.Lock()
		for _, f := range c.frames {
			if f.Type == msgType {
				c.mu.Unlock()
				return f
			}
		}
		c.mu.Unlock()
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("timed out waiting for frame type %s", msgType)
	return OutboundEnvelope{}
}

func newTestRoom(t *testing.T, pondID string) (*Room, context.CancelFunc) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	rm := NewRoom(Config{
		RoomID:         "room_unit_" + pondID,
		PondID:         pondID,
		RoomType:       TypePublic,
		MaxPlayers:     50,
		TickRateHz:     15,
		ReconnectGrace: 5 * time.Second,
	}, logger, security.NewAuditor(logger, 50), nil)
	go rm.Run(ctx)
	return rm, cancel
}

func TestRoomStationSitOccupiedAndDraw(t *testing.T) {
	rm, cancel := newTestRoom(t, "pond_jakarta_lele")
	defer cancel()

	subA := &captureSub{sid: "sA", pid: "pA"}
	subB := &captureSub{sid: "sB", pid: "pB"}

	if _, err := rm.Join(context.Background(), JoinRequest{PlayerID: "pA", DisplayName: "AnglerA", Subscriber: subA}); err != nil {
		t.Fatalf("join A: %v", err)
	}
	if _, err := rm.Join(context.Background(), JoinRequest{PlayerID: "pB", DisplayName: "AnglerB", Subscriber: subB}); err != nil {
		t.Fatalf("join B: %v", err)
	}

	rm.HandleStationAction("pA", "req1", "sit", 7)
	upd := subA.waitForType(t, "STATION_UPDATED", time.Second)
	pMap := upd.Payload.(map[string]any)
	if int(pMap["station_id"].(float64)) != 7 {
		t.Fatalf("expected pA seated at 7, got %v", pMap["station_id"])
	}

	// Player B trying to sit on occupied station 7 must get ERR_STATION_OCCUPIED
	rm.HandleStationAction("pB", "req2", "sit", 7)
	errEnv := subB.waitForType(t, "ERROR", time.Second)
	eMap := errEnv.Payload.(map[string]any)
	if eMap["code"] != "ERR_STATION_OCCUPIED" {
		t.Fatalf("expected ERR_STATION_OCCUPIED, got %v", eMap["code"])
	}

	// Player B drawing random lapak must receive a valid station != 7
	rm.HandleStationAction("pB", "req3", "draw", 0)
	deadline := time.Now().Add(time.Second)
	gotB := 0
	for time.Now().Before(deadline) {
		subB.mu.Lock()
		for _, f := range subB.frames {
			if f.Type == "STATION_UPDATED" {
				pm := f.Payload.(map[string]any)
				if pm["player_id"] == "pB" && int(pm["station_id"].(float64)) > 0 {
					gotB = int(pm["station_id"].(float64))
				}
			}
		}
		subB.mu.Unlock()
		if gotB > 0 {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if gotB == 0 || gotB == 7 {
		t.Fatalf("expected drawn station for pB in 1..50 excluding 7, got %d", gotB)
	}
}

func TestRoomRefreshPlayerProfileSyncsCharacterCustomization(t *testing.T) {
	rm, cancel := newTestRoom(t, "pond_jakarta_lele")
	defer cancel()

	subA := &captureSub{sid: "sA", pid: "pA"}
	subB := &captureSub{sid: "sB", pid: "pB"}
	if _, err := rm.Join(context.Background(), JoinRequest{PlayerID: "pA", DisplayName: "AnglerA", Subscriber: subA}); err != nil {
		t.Fatalf("join A: %v", err)
	}
	if _, err := rm.Join(context.Background(), JoinRequest{PlayerID: "pB", DisplayName: "AnglerB", Subscriber: subB}); err != nil {
		t.Fatalf("join B: %v", err)
	}

	// Clear initial join frames on B
	subB.mu.Lock()
	subB.frames = nil
	subB.mu.Unlock()

	rm.RefreshPlayerProfile("pA", &database.PlayerProfile{
		UserID:            "pA",
		DisplayName:       "SitiGalatama",
		AvatarID:          "avatar_default_01",
		CharacterSkin:     "angler_jacket_blue",
		HatCosmetic:       "cap_galatama",
		StarlightCosmetic: "starlight_cyan",
		Gender:            "female",
		Hairstyle:         "ponytail",
		HairColor:         "burgundy",
		SkinTone:          "kuning_langsat",
		WearCap:           false,
	})

	env := subB.waitForType(t, "PLAYER_JOINED", time.Second)
	pm := env.Payload.(map[string]any)
	if pm["profile_updated"] != true {
		t.Fatalf("expected profile_updated=true, got %v", pm["profile_updated"])
	}
	pObj := pm["player"].(map[string]any)
	app := pObj["appearance"].(map[string]any)
	if app["gender"] != "female" || app["hairstyle"] != "ponytail" || app["hair_color"] != "burgundy" || app["skin_tone"] != "kuning_langsat" || app["wear_cap"] != false {
		t.Fatalf("unexpected synced appearance: %+v", app)
	}
}

func TestRoomChumForbiddenSendsLocalizedMessageCode(t *testing.T) {
	// Bogor VIP forbids chumming (AllowChummingBoman=false)
	rm, cancel := newTestRoom(t, "pond_bogor_vip")
	defer cancel()

	sub := &captureSub{sid: "s1", pid: "p1"}
	if _, err := rm.Join(context.Background(), JoinRequest{
		PlayerID:    "p1",
		DisplayName: "VIPAngler",
		Subscriber:  sub,
		Equipment:   player.EquipmentConfig{RodID: "rod_bamboo_starter"},
	}); err != nil {
		t.Fatalf("join: %v", err)
	}
	rm.HandleStationAction("p1", "sit1", "sit", 12)
	sub.waitForType(t, "STATION_UPDATED", time.Second)

	rm.HandleChumRequest("p1", "chum1", 0.5, 0.0, 1.0)
	viol := sub.waitForType(t, "RULE_VIOLATION", time.Second)
	vm := viol.Payload.(map[string]any)
	if vm["message_code"] != "srv_viol_chum_forbidden" {
		t.Fatalf("expected message_code=srv_viol_chum_forbidden, got %v", vm["message_code"])
	}
	errEnv := sub.waitForType(t, "ERROR", time.Second)
	em := errEnv.Payload.(map[string]any)
	if em["code"] != "ERR_CHUM_FORBIDDEN" {
		t.Fatalf("expected ERR_CHUM_FORBIDDEN, got %v", em["code"])
	}
}
