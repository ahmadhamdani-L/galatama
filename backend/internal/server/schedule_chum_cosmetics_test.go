package server_test

import (
	"context"
	"encoding/json"
	"net/http"
	"testing"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/websocket"
)

func TestScheduledTournamentsChumBomanAndPrestigeCosmetics(t *testing.T) {
	inst, ts, wsURL := newFullGameplayTestServer(t)

	// 1. Verify GET /api/v1/tournaments/schedule & scheduled_event in GET /api/v1/rooms
	respSched, err := http.Get(ts.URL + "/api/v1/tournaments/schedule")
	if err != nil || respSched.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/tournaments/schedule failed: %v", err)
	}
	var sched struct {
		Timezone  string `json:"timezone"`
		NextEvent *struct {
			EventID string `json:"event_id"`
			PondID  string `json:"pond_id"`
		} `json:"next_event"`
		Schedule []struct {
			EventID string `json:"event_id"`
			Title   string `json:"title"`
		} `json:"schedule"`
	}
	decodeBody(t, respSched, &sched)
	if sched.Timezone != "WIB (UTC+7)" || len(sched.Schedule) != 4 || sched.NextEvent == nil {
		t.Fatalf("unexpected tournament schedule payload: %+v", sched)
	}

	respRooms, err := http.Get(ts.URL + "/api/v1/rooms")
	if err != nil || respRooms.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/rooms failed: %v", err)
	}
	var roomsPayload struct {
		ScheduledEvent struct {
			Timezone string `json:"timezone"`
		} `json:"scheduled_event"`
	}
	decodeBody(t, respRooms, &roomsPayload)
	if roomsPayload.ScheduledEvent.Timezone != "WIB (UTC+7)" {
		t.Fatalf("expected scheduled_event in GET /api/v1/rooms, got %+v", roomsPayload.ScheduledEvent)
	}

	// 2. Verify Expanded Prestige Cosmetics (total equipment catalog >= 36) & Buy + Equip Skin, Hat, Starlight
	tok, uid := mustGuest(t, ts.URL, "SultanKosmetik")
	// Grant sufficient Gold & Level-equivalent funds via authoritative ledger for test
	_, _, err = inst.Store.ApplyCurrencyMutation(context.Background(), database.CurrencyMutation{
		UserID:         uid,
		IdempotencyKey: "test_grant_cosmetics_" + uid,
		Currency:       database.CurrencyGold,
		Delta:          5000,
		Reason:         "test_grant",
	})
	if err != nil {
		t.Fatalf("failed to grant gold: %v", err)
	}

	respCat, err := http.Get(ts.URL + "/api/v1/shop/catalog")
	if err != nil || respCat.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/shop/catalog failed: %v", err)
	}
	var cat struct {
		Equipment []struct {
			ID string `json:"id"`
		} `json:"equipment"`
	}
	decodeBody(t, respCat, &cat)
	if len(cat.Equipment) < 36 {
		t.Fatalf("expected >= 36 catalog equipment/cosmetic items, got %d", len(cat.Equipment))
	}

	for _, eqID := range []string{"skin_jersey_merah_putih", "hat_kacamata_pro", "cosmetic_starlight_cyan"} {
		buyRes := postJSON(t, ts.URL+"/api/v1/shop/buy-equipment", tok, map[string]any{
			"equipment_id":    eqID,
			"currency":        "gold",
			"idempotency_key": "buy_" + eqID + "_" + uid,
		})
		if buyRes.StatusCode != http.StatusOK {
			t.Fatalf("buy %s failed with status %d", eqID, buyRes.StatusCode)
		}
		buyRes.Body.Close()

		eqRes := postJSON(t, ts.URL+"/api/v1/inventory/equip", tok, map[string]any{
			"equipment_id": eqID,
		})
		if eqRes.StatusCode != http.StatusOK {
			t.Fatalf("equip %s failed with status %d", eqID, eqRes.StatusCode)
		}
		eqRes.Body.Close()
	}

	prof, _, err := inst.Store.GetProfileAndCurrencies(context.Background(), uid)
	if err != nil {
		t.Fatalf("GetProfileAndCurrencies failed: %v", err)
	}
	if prof.CharacterSkin != "jersey_merah_putih" || prof.HatCosmetic != "kacamata_pro" || prof.StarlightCosmetic != "starlight_cyan" {
		t.Fatalf("expected new prestige cosmetics equipped, got skin=%s hat=%s starlight=%s", prof.CharacterSkin, prof.HatCosmetic, prof.StarlightCosmetic)
	}

	// 3. Verify Deliberate "Ngebom Umpan" (CHUM_REQUEST -> CHUM_ACCEPTED) in pond_jakarta_lele
	c := dialWS(t, wsURL)
	authWS(t, c, tok, "")
	writeWSEnv(t, c, 1, websocket.MsgJoinRoom, 1, map[string]any{
		"mode":      "quickplay",
		"pond_id":   "pond_jakarta_lele",
		"room_type": "public",
	})
	_ = readUntilType(t, c, websocket.MsgRoomJoined, 2*time.Second)
	_ = readUntilType(t, c, websocket.MsgRoomSnapshot, 2*time.Second)

	writeWSEnv(t, c, 1, websocket.MsgStationAction, 2, map[string]any{
		"action":     "sit",
		"station_id": 12,
	})
	_ = readUntilType(t, c, websocket.MsgStationUpdated, 2*time.Second)

	writeWSEnv(t, c, 1, websocket.MsgChumRequest, 3, map[string]any{
		"power": 0.65,
		"dir_x": 0.0,
		"dir_z": 1.0,
	})
	chumRaw := readUntilType(t, c, websocket.MsgChumAccepted, 2*time.Second)
	var chumEv struct {
		ScentPlume float64 `json:"scent_plume"`
		ChumUsed   int     `json:"chum_used"`
		ChumMax    int     `json:"chum_max"`
	}
	_ = json.Unmarshal(chumRaw, &chumEv)
	if chumEv.ChumUsed != 1 || chumEv.ChumMax != 3 || chumEv.ScentPlume < 0.45 {
		t.Fatalf("unexpected CHUM_ACCEPTED payload: %+v", chumEv)
	}

	// 4. Verify Strict Pond Rule Enforcement: CHUM_REQUEST MUST be rejected in pond_bogor_vip!
	tokVIP, _ := mustGuest(t, ts.URL, "AnglerVIPRule")
	cVIP := dialWS(t, wsURL)
	authWS(t, cVIP, tokVIP, "")
	writeWSEnv(t, cVIP, 1, websocket.MsgJoinRoom, 1, map[string]any{
		"mode":      "quickplay",
		"pond_id":   "pond_bogor_vip",
		"room_type": "public",
	})
	_ = readUntilType(t, cVIP, websocket.MsgRoomJoined, 2*time.Second)
	_ = readUntilType(t, cVIP, websocket.MsgRoomSnapshot, 2*time.Second)
	writeWSEnv(t, cVIP, 1, websocket.MsgStationAction, 2, map[string]any{
		"action":     "sit",
		"station_id": 10,
	})
	_ = readUntilType(t, cVIP, websocket.MsgStationUpdated, 2*time.Second)
	writeWSEnv(t, cVIP, 1, websocket.MsgChumRequest, 3, map[string]any{
		"power": 0.60,
		"dir_x": 0.0,
		"dir_z": 1.0,
	})
	errRaw := readUntilType(t, cVIP, websocket.MsgError, 2*time.Second)
	var errEv struct {
		Code string `json:"code"`
	}
	_ = json.Unmarshal(errRaw, &errEv)
	if errEv.Code != "ERR_CHUM_FORBIDDEN" {
		t.Fatalf("expected ERR_CHUM_FORBIDDEN at pond_bogor_vip, got %s", errEv.Code)
	}
}
