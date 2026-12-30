package server

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/matchmaking"
	"galatama/backend/internal/player"
	"galatama/backend/internal/room"
)

func newTestServerInstance(t *testing.T) *Instance {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	t.Cleanup(cancel)
	return NewInstance(Options{
		RootCtx:        ctx,
		Logger:         slog.New(slog.NewTextHandler(io.Discard, nil)),
		JWTSecret:      "test-secret-key",
		TickRateHz:     20,
		ReconnectGrace: 10 * time.Second,
	})
}

func httpJSON(t *testing.T, handler http.Handler, method, path, token string, body any) (int, map[string]any) {
	t.Helper()
	var buf bytes.Buffer
	if body != nil {
		if err := json.NewEncoder(&buf).Encode(body); err != nil {
			t.Fatalf("encode body: %v", err)
		}
	}
	req := httptest.NewRequest(method, path, &buf)
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rr := httptest.NewRecorder()
	handler.ServeHTTP(rr, req)
	var out map[string]any
	_ = json.Unmarshal(rr.Body.Bytes(), &out)
	return rr.Code, out
}

func registerGuestHTTP(t *testing.T, handler http.Handler, name string) (string, string) {
	t.Helper()
	code, resp := httpJSON(t, handler, "POST", "/api/v1/auth/guest", "", map[string]any{
		"display_name": name,
	})
	if code != http.StatusOK {
		t.Fatalf("guest login %s failed (%d): %+v", name, code, resp)
	}
	user := resp["user"].(map[string]any)
	return user["id"].(string), resp["access_token"].(string)
}

func TestBaitGiftAndTwoWayBarterAtomicity(t *testing.T) {
	inst := newTestServerInstance(t)

	uidA, tokA := registerGuestHTTP(t, inst.Handler, "PancingAlpha")
	uidB, tokB := registerGuestHTTP(t, inst.Handler, "PancingBeta")
	uidC, _ := registerGuestHTTP(t, inst.Handler, "OrangAsing")

	// Seed deterministic bait stock
	_, _ = inst.Store.AdjustInventoryItem(context.Background(), uidA, "bait_ingredient", "ing_kroto_kristal", 10, nil)
	_, _ = inst.Store.AdjustInventoryItem(context.Background(), uidB, "bait_ingredient", "ing_essen_lele", 10, nil)

	// 1. Gifting to non-friend / non-clan must be forbidden (403)
	code, _ := httpJSON(t, inst.Handler, "POST", "/api/v1/social/bait-gift", tokA, map[string]any{
		"target_user_id": uidC, "item_type": "bait_ingredient", "item_id": "ing_kroto_kristal", "quantity": 2,
	})
	if code != http.StatusForbidden {
		t.Fatalf("expected 403 gifting to stranger, got %d", code)
	}

	// Make A & B accepted friends
	c1, _ := httpJSON(t, inst.Handler, "POST", "/api/v1/friends/request", tokA, map[string]any{"target_user_id": uidB})
	c2, _ := httpJSON(t, inst.Handler, "POST", "/api/v1/friends/accept", tokB, map[string]any{"requester_user_id": uidA})
	if c1 != http.StatusOK || c2 != http.StatusOK {
		t.Fatalf("friend link failed: %d / %d", c1, c2)
	}

	// 2. Direct Gift A -> B transfers 3 kroto atomically
	code, giftResp := httpJSON(t, inst.Handler, "POST", "/api/v1/social/bait-gift", tokA, map[string]any{
		"target_user_id": uidB, "item_type": "bait_ingredient", "item_id": "ing_kroto_kristal", "quantity": 3, "note": "Buat mancing bareng!",
	})
	if code != http.StatusOK || giftResp["trade"] == nil {
		t.Fatalf("gift failed (%d): %+v", code, giftResp)
	}

	qtyOf := func(uid, itemID string) int {
		inv, _ := inst.Store.ListPlayerInventory(context.Background(), uid)
		for _, it := range inv {
			if it.ItemType == "bait_ingredient" && it.ItemID == itemID {
				return it.Quantity
			}
		}
		return 0
	}
	if qtyOf(uidA, "ing_kroto_kristal") != 7 || qtyOf(uidB, "ing_kroto_kristal") != 3 {
		t.Fatalf("unexpected gift stock: A=%d B=%d", qtyOf(uidA, "ing_kroto_kristal"), qtyOf(uidB, "ing_kroto_kristal"))
	}

	// 3. Create 2-way barter A offers 4 kroto for B's 5 essen_lele -> escrowed immediately!
	code, barResp := httpJSON(t, inst.Handler, "POST", "/api/v1/social/bait-trade", tokA, map[string]any{
		"target_user_id":    uidB,
		"offer_item_type":   "bait_ingredient",
		"offer_item_id":     "ing_kroto_kristal",
		"offer_qty":         4,
		"request_item_type": "bait_ingredient",
		"request_item_id":   "ing_essen_lele",
		"request_qty":       5,
	})
	if code != http.StatusCreated {
		t.Fatalf("create barter failed (%d): %+v", code, barResp)
	}
	tradeID := barResp["trade"].(map[string]any)["id"].(string)
	if qtyOf(uidA, "ing_kroto_kristal") != 3 {
		t.Fatalf("expected sender kroto escrowed down to 3, got %d", qtyOf(uidA, "ing_kroto_kristal"))
	}

	// 4. B accepts barter -> atomic swap & double-accept rejected (409)
	essenABefore := qtyOf(uidA, "ing_essen_lele")
	essenBBefore := qtyOf(uidB, "ing_essen_lele")
	code, accResp := httpJSON(t, inst.Handler, "POST", "/api/v1/social/bait-trade/"+tradeID+"/accept", tokB, nil)
	if code != http.StatusOK {
		t.Fatalf("accept barter failed (%d): %+v", code, accResp)
	}
	if qtyOf(uidB, "ing_kroto_kristal") != 7 || qtyOf(uidA, "ing_essen_lele") != essenABefore+5 || qtyOf(uidB, "ing_essen_lele") != essenBBefore-5 {
		t.Fatalf("unexpected post-barter stock: B.kroto=%d A.essen=%d B.essen=%d", qtyOf(uidB, "ing_kroto_kristal"), qtyOf(uidA, "ing_essen_lele"), qtyOf(uidB, "ing_essen_lele"))
	}
	codeDup, _ := httpJSON(t, inst.Handler, "POST", "/api/v1/social/bait-trade/"+tradeID+"/accept", tokB, nil)
	if codeDup != http.StatusConflict {
		t.Fatalf("expected 409 on double accept, got %d", codeDup)
	}

	// 5. Create another barter and decline -> escrowed items refunded back to sender!
	code, bar2 := httpJSON(t, inst.Handler, "POST", "/api/v1/social/bait-trade", tokA, map[string]any{
		"target_user_id": uidB, "offer_item_type": "bait_ingredient", "offer_item_id": "ing_kroto_kristal", "offer_qty": 2,
		"request_item_type": "bait_ingredient", "request_item_id": "ing_essen_lele", "request_qty": 1,
	})
	if code != http.StatusCreated {
		t.Fatalf("barter 2 failed (%d): %+v", code, bar2)
	}
	tid2 := bar2["trade"].(map[string]any)["id"].(string)
	if qtyOf(uidA, "ing_kroto_kristal") != 1 {
		t.Fatalf("expected escrow to 1, got %d", qtyOf(uidA, "ing_kroto_kristal"))
	}
	code, _ = httpJSON(t, inst.Handler, "POST", "/api/v1/social/bait-trade/"+tid2+"/decline", tokB, nil)
	if code != http.StatusOK || qtyOf(uidA, "ing_kroto_kristal") != 3 {
		t.Fatalf("expected decline refund to 3, code=%d qty=%d", code, qtyOf(uidA, "ing_kroto_kristal"))
	}
}

type testSub struct {
	pid string
	ch  chan room.OutboundEnvelope
}

func (s *testSub) SessionID() string { return "sess_" + s.pid }
func (s *testSub) PlayerID() string  { return s.pid }
func (s *testSub) SendRaw(raw []byte) bool {
	var env room.OutboundEnvelope
	if err := json.Unmarshal(raw, &env); err == nil {
		select {
		case s.ch <- env:
		default:
		}
	}
	return true
}

func TestClanWar5v5AndMultiStageBracketTournament(t *testing.T) {
	inst := newTestServerInstance(t)

	uidA, tokA := registerGuestHTTP(t, inst.Handler, "KaptenNaga")
	uidB, tokB := registerGuestHTTP(t, inst.Handler, "KaptenElang")
	uidC, tokC := registerGuestHTTP(t, inst.Handler, "KaptenHiu")

	// Create 3 clans
	httpJSON(t, inst.Handler, "POST", "/api/v1/clans", tokA, map[string]any{"tag": "NAGA", "name": "Naga Empang"})
	httpJSON(t, inst.Handler, "POST", "/api/v1/clans", tokB, map[string]any{"tag": "ELNG", "name": "Elang Malam"})
	httpJSON(t, inst.Handler, "POST", "/api/v1/clans", tokC, map[string]any{"tag": "HIU", "name": "Hiu Betawi"})

	// Create 5v5 Clan War room via HTTP
	code, cwResp := httpJSON(t, inst.Handler, "POST", "/api/v1/clans/war/match", tokA, map[string]any{
		"pond_id": "pond_bogor_vip", "duration_seconds": 30,
	})
	if code != http.StatusCreated {
		t.Fatalf("create clan war match failed (%d): %+v", code, cwResp)
	}
	cwRoomID := cwResp["room"].(map[string]any)["room_id"].(string)
	cwRoom, ok := inst.Matchmaking.GetRoom(cwRoomID)
	if !ok {
		t.Fatal("clan war room not found")
	}

	subA := &testSub{pid: uidA, ch: make(chan room.OutboundEnvelope, 64)}
	subB := &testSub{pid: uidB, ch: make(chan room.OutboundEnvelope, 64)}
	subC := &testSub{pid: uidC, ch: make(chan room.OutboundEnvelope, 64)}

	if _, err := cwRoom.Join(context.Background(), room.JoinRequest{PlayerID: uidA, DisplayName: "KaptenNaga", ClanTag: "NAGA", Subscriber: subA}); err != nil {
		t.Fatalf("clan A join failed: %v", err)
	}
	// Clan B locks into open slot B
	if _, err := cwRoom.Join(context.Background(), room.JoinRequest{PlayerID: uidB, DisplayName: "KaptenElang", ClanTag: "ELNG", Subscriber: subB}); err != nil {
		t.Fatalf("clan B join failed: %v", err)
	}
	// Clan C (3rd clan) must be rejected!
	if _, err := cwRoom.Join(context.Background(), room.JoinRequest{PlayerID: uidC, DisplayName: "KaptenHiu", ClanTag: "HIU", Subscriber: subC}); err != room.ErrClanMismatch {
		t.Fatalf("expected ErrClanMismatch for 3rd clan, got %v", err)
	}

	// Verify GET /api/v1/clans/war/matches lists the live 5v5 room
	code, listResp := httpJSON(t, inst.Handler, "GET", "/api/v1/clans/war/matches", "", nil)
	if code != http.StatusOK || len(listResp["matches"].([]any)) == 0 {
		t.Fatalf("expected active clan war match in listing, got (%d) %+v", code, listResp)
	}

	// 2. Multi-Stage Bracket Tournament: Qualifier (2s) -> Grand Final (2s) with 3 entrants (Top 2 advance!)
	brm, err := inst.Matchmaking.CreateRoom(context.Background(), matchmaking.CreateRoomSpec{
		PondID:           "pond_jakarta_lele",
		RoomType:         room.TypeTournament,
		OwnerPlayerID:    uidA,
		MaxPlayers:       10,
		DurationSeconds:  4,
		BracketMode:      true,
		QualifierSeconds: 2,
		FinalistCut:      2,
	})
	if err != nil {
		t.Fatalf("create bracket tournament failed: %v", err)
	}
	s1 := &testSub{pid: uidA, ch: make(chan room.OutboundEnvelope, 64)}
	s2 := &testSub{pid: uidB, ch: make(chan room.OutboundEnvelope, 64)}
	s3 := &testSub{pid: uidC, ch: make(chan room.OutboundEnvelope, 64)}
	for _, pair := range []struct {
		id  string
		sub *testSub
	}{{uidA, s1}, {uidB, s2}, {uidC, s3}} {
		if _, err := brm.Join(context.Background(), room.JoinRequest{
			PlayerID: pair.id, DisplayName: pair.id, Subscriber: pair.sub,
			Equipment: player.EquipmentConfig{RodID: "rod_bamboo_starter", HookID: "hook_carbon_s6", LineID: "line_mono_6lb"},
		}); err != nil {
			t.Fatalf("bracket join %s failed: %v", pair.id, err)
		}
	}
	// Wait for TOURNAMENT_STAGE_UPDATE (QUALIFIER -> FINAL) & TOURNAMENT_STATE (ENDING + dual_awards)
	gotStageFinal := false
	gotBracketEnd := false
	gotNotFinalist := false
	var eliminatedID string
	deadline := time.After(7 * time.Second)
	for !(gotStageFinal && gotBracketEnd) {
		select {
		case env := <-s1.ch:
			if env.Type == "ERROR" && env.Payload.(map[string]any)["code"] == "ERR_NOT_FINALIST" {
				gotNotFinalist = true
			} else if env.Type == "TOURNAMENT_STAGE_UPDATE" {
				pm := env.Payload.(map[string]any)
				if pm["stage"] == "FINAL" {
					gotStageFinal = true
					fids := pm["finalist_ids"].([]any)
					eids := pm["eliminated_ids"].([]any)
					if len(fids) != 2 || len(eids) != 1 {
						t.Fatalf("expected 2 finalists & 1 eliminated, got finalists=%v eliminated=%v", fids, eids)
					}
					eliminatedID = eids[0].(string)
					// Eliminated player attempting to cast in FINAL must get ERR_NOT_FINALIST
					brm.HandleStationAction(eliminatedID, "st1", "sit", 10)
					brm.HandleCastRequest(eliminatedID, "cast_elim", 0.5, 0, 1, 10, 42, false)
				}
			} else if env.Type == "TOURNAMENT_STATE" {
				pm := env.Payload.(map[string]any)
				if pm["state"] == "ENDING" && pm["bracket_mode"] == true {
					if _, hasDual := pm["dual_awards"]; !hasDual {
						t.Fatalf("expected dual_awards in bracket final payload, got %+v", pm)
					}
					gotBracketEnd = true
				}
			}
		case <-deadline:
			t.Fatalf("timed out waiting for bracket stage=%v end=%v", gotStageFinal, gotBracketEnd)
		}
	}
	if eliminatedID == "" {
		t.Fatal("expected eliminated player id")
	}
	// Verify eliminated player actually received ERR_NOT_FINALIST
	elimSub := map[string]*testSub{uidA: s1, uidB: s2, uidC: s3}[eliminatedID]
	errDeadline := time.After(500 * time.Millisecond)
	for !gotNotFinalist {
		select {
		case ev := <-elimSub.ch:
			if ev.Type == "ERROR" && ev.Payload.(map[string]any)["code"] == "ERR_NOT_FINALIST" {
				gotNotFinalist = true
			}
		case <-errDeadline:
			t.Fatal("expected eliminated player to receive ERR_NOT_FINALIST when casting during FINAL")
		}
	}
	_ = database.ErrNotFound
}
