package matchmaking

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"sync"
	"testing"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/redis"
	"galatama/backend/internal/room"
	"galatama/backend/internal/security"
)

type mmSub struct {
	mu     sync.Mutex
	sid    string
	pid    string
	frames []room.OutboundEnvelope
}

func (s *mmSub) SessionID() string { return s.sid }
func (s *mmSub) PlayerID() string  { return s.pid }
func (s *mmSub) SendRaw(raw []byte) bool {
	var env room.OutboundEnvelope
	if err := json.Unmarshal(raw, &env); err == nil {
		s.mu.Lock()
		s.frames = append(s.frames, env)
		s.mu.Unlock()
	}
	return true
}

func newTestManager(t *testing.T) (*Manager, *database.MemoryStore, context.CancelFunc) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	store := database.NewMemoryStore()
	coord := redis.NewMemoryCoordinator()
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	mm := NewManager(ctx, store, coord, logger, security.NewAuditor(logger, 50), 15, 5*time.Second, nil)
	return mm, store, cancel
}

func TestMatchmakingQuickPlayPrivateCodeAndBusiestRoom(t *testing.T) {
	mm, _, cancel := newTestManager(t)
	defer cancel()

	// 1. QuickPlay creates a public room and reuses it for the 2nd player on the same pond
	sub1 := &mmSub{sid: "s1", pid: "u1"}
	sub2 := &mmSub{sid: "s2", pid: "u2"}
	rm1, _, err := mm.JoinPlayerToRoom(context.Background(), "quickplay", "pond_jakarta_lele", room.TypePublic, "", "", "", room.JoinRequest{
		PlayerID: "u1", DisplayName: "Angler1", Subscriber: sub1,
	})
	if err != nil {
		t.Fatalf("quickplay join 1 failed: %v", err)
	}
	rm2, _, err := mm.JoinPlayerToRoom(context.Background(), "quickplay", "pond_jakarta_lele", room.TypePublic, "", "", "", room.JoinRequest{
		PlayerID: "u2", DisplayName: "Angler2", Subscriber: sub2,
	})
	if err != nil {
		t.Fatalf("quickplay join 2 failed: %v", err)
	}
	rid1 := rm1.GetSummary().RoomID
	rid2 := rm2.GetSummary().RoomID
	if rid1 != rid2 {
		t.Fatalf("expected quickplay to reuse same public room, got %s vs %s", rid1, rid2)
	}

	// Busiest room should return rm1 with 2 players
	busiest := mm.FindBusiestPublicRoomSummary()
	if busiest == nil || busiest.RoomID != rid1 || busiest.CurrentPlayers != 2 {
		t.Fatalf("expected busiest room %s with 2 players, got %+v", rid1, busiest)
	}

	// 2. Private room enforces password verification
	priv, err := mm.CreateRoom(context.Background(), CreateRoomSpec{
		PondID:        "pond_cikole",
		RoomType:      room.TypePrivate,
		OwnerPlayerID: "u1",
		Password:      "rahasia99",
		MaxPlayers:    10,
	})
	if err != nil {
		t.Fatalf("create private room failed: %v", err)
	}
	code := priv.GetSummary().InviteCode
	if code == "" {
		t.Fatal("expected non-empty invite code for private room")
	}

	sub3 := &mmSub{sid: "s3", pid: "u3"}
	if _, _, err := mm.JoinPlayerToRoom(context.Background(), "code", "", "", "", code, "wrongpass", room.JoinRequest{
		PlayerID: "u3", DisplayName: "Angler3", Subscriber: sub3,
	}); err != ErrWrongRoomPassword {
		t.Fatalf("expected ErrWrongRoomPassword, got %v", err)
	}
	if _, _, err := mm.JoinPlayerToRoom(context.Background(), "code", "", "", "", code, "rahasia99", room.JoinRequest{
		PlayerID: "u3", DisplayName: "Angler3", Subscriber: sub3,
	}); err != nil {
		t.Fatalf("expected private room join with right password to succeed, got %v", err)
	}
}

func TestMatchmakingSyncPlayerProfileInRoomBroadcastsAppearance(t *testing.T) {
	mm, store, cancel := newTestManager(t)
	defer cancel()

	_, _, _, err := store.CreateGuestUser(context.Background(), "u1", "dev1", "hash1", "Pemancing1", "rt1")
	if err != nil {
		t.Fatalf("create guest u1: %v", err)
	}
	sub1 := &mmSub{sid: "s1", pid: "u1"}
	sub2 := &mmSub{sid: "s2", pid: "u2"}
	if _, _, err := mm.JoinPlayerToRoom(context.Background(), "quickplay", "pond_subang", room.TypePublic, "", "", "", room.JoinRequest{
		PlayerID: "u1", DisplayName: "Pemancing1", Subscriber: sub1,
	}); err != nil {
		t.Fatalf("join u1: %v", err)
	}
	if _, _, err := mm.JoinPlayerToRoom(context.Background(), "quickplay", "pond_subang", room.TypePublic, "", "", "", room.JoinRequest{
		PlayerID: "u2", DisplayName: "Pemancing2", Subscriber: sub2,
	}); err != nil {
		t.Fatalf("join u2: %v", err)
	}

	sub2.mu.Lock()
	sub2.frames = nil
	sub2.mu.Unlock()

	prof, err := store.UpdateCharacterAppearance(context.Background(), "u1", "female", "bob", "chestnut", "cerah", false)
	if err != nil {
		t.Fatalf("UpdateCharacterAppearance: %v", err)
	}
	mm.SyncPlayerProfileInRoom("u1", prof)

	deadline := time.Now().Add(time.Second)
	found := false
	for time.Now().Before(deadline) {
		sub2.mu.Lock()
		for _, f := range sub2.frames {
			if f.Type == "PLAYER_JOINED" {
				pm := f.Payload.(map[string]any)
				if pm["profile_updated"] == true {
					pObj := pm["player"].(map[string]any)
					app := pObj["appearance"].(map[string]any)
					if app["gender"] == "female" && app["hairstyle"] == "bob" && app["hair_color"] == "chestnut" && app["skin_tone"] == "cerah" && app["wear_cap"] == false {
						found = true
					}
				}
			}
		}
		sub2.mu.Unlock()
		if found {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if !found {
		t.Fatal("expected SyncPlayerProfileInRoom to broadcast updated character customization to peer")
	}
}
