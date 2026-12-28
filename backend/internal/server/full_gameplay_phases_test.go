package server_test

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"galatama/backend/internal/server"
	"galatama/backend/internal/shop"
	"galatama/backend/internal/websocket"
)

func newFullGameplayTestServer(t *testing.T) (*server.Instance, *httptest.Server, string) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	t.Cleanup(cancel)

	inst := server.NewInstance(server.Options{
		RootCtx:        ctx,
		Logger:         slog.New(slog.NewTextHandler(io.Discard, nil)),
		JWTSecret:      "full-gameplay-test-jwt",
		GoogleVerifier: &stubGoogleVerifier{},
		ReceiptVerifier: &shop.HMACReceiptVerifier{
			ServerSecret: "test-gplay-secret",
		},
		AdMobSecret:    "test-admob-secret",
		TickRateHz:     20,
		ReconnectGrace: 10 * time.Second,
		BiteDelayScale: 0.04, // Fast deterministic ~100-200ms bite delay for integration tests
	})
	ts := httptest.NewServer(inst.Handler)
	t.Cleanup(ts.Close)
	wsURL := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"
	return inst, ts, wsURL
}

func TestFullFishingLifecycleAntiCheatLeaderboardAndTournament(t *testing.T) {
	inst, ts, wsURL := newFullGameplayTestServer(t)

	tokA, idA := mustGuest(t, ts.URL, "JuaraSubang")
	tokB, _ := mustGuest(t, ts.URL, "PenantangBogor")

	// Create a Tournament Room (entry cost = 1 ticket)
	tournResp := postJSON(t, ts.URL+"/api/v1/rooms", tokA, map[string]any{
		"pond_id":          "pond_subang",
		"room_type":        "tournament",
		"ranking_mode":     "heaviest_single",
		"duration_seconds": 60,
	})
	if tournResp.StatusCode != http.StatusCreated {
		t.Fatalf("create tournament room failed: %d", tournResp.StatusCode)
	}
	var tournOut struct {
		Room struct {
			RoomID string `json:"room_id"`
		} `json:"room"`
	}
	decodeBody(t, tournResp, &tournOut)

	cA := dialWS(t, wsURL)
	cB := dialWS(t, wsURL)
	authWS(t, cA, tokA, "")
	authWS(t, cB, tokB, "")

	writeWSEnv(t, cA, 1, websocket.MsgJoinRoom, 1, map[string]any{"mode": "direct", "room_id": tournOut.Room.RoomID})
	_ = readUntilType(t, cA, websocket.MsgRoomJoined, 2*time.Second)
	_ = readUntilType(t, cA, websocket.MsgRoomSnapshot, 2*time.Second)

	// Verify 1 Tournament Ticket was deducted (starter 3 -> 2)
	_, currAfterEntry, _ := inst.Store.GetProfileAndCurrencies(context.Background(), idA)
	if currAfterEntry.TicketBalance != 2 {
		t.Fatalf("expected ticket balance 2 after tournament entry, got %d", currAfterEntry.TicketBalance)
	}

	writeWSEnv(t, cB, 1, websocket.MsgJoinRoom, 1, map[string]any{"mode": "direct", "room_id": tournOut.Room.RoomID})
	_ = readUntilType(t, cB, websocket.MsgRoomJoined, 2*time.Second)
	_ = readUntilType(t, cB, websocket.MsgRoomSnapshot, 2*time.Second)

	// 1. Casting while standing must be rejected
	writeWSEnv(t, cA, 1, websocket.MsgCastRequest, 2, map[string]any{"power": 0.75, "dir_x": 0.0, "dir_z": 1.0, "distance": 15.0})
	castErr := readUntilType(t, cA, websocket.MsgError, 2*time.Second)
	if !strings.Contains(string(castErr), "ERR_MUST_SIT_AT_STATION") {
		t.Fatalf("expected ERR_MUST_SIT_AT_STATION, got %s", string(castErr))
	}

	// 2. Sit at Lapak #10, attach bait onto hook, and cast
	writeWSEnv(t, cA, 1, websocket.MsgStationAction, 3, map[string]any{"action": "sit", "station_id": 10})
	_ = readUntilType(t, cA, websocket.MsgStationUpdated, 2*time.Second)

	writeWSEnv(t, cA, 1, websocket.MsgAttachBait, 4, map[string]any{"bait_id": "bait_pelet_standar", "bait_size": "medium"})
	_ = readUntilType(t, cA, websocket.MsgBaitAttached, 2*time.Second)
	_ = readUntilType(t, cB, websocket.MsgBaitAttached, 2*time.Second)

	writeWSEnv(t, cA, 1, websocket.MsgCastRequest, 5, map[string]any{"standing_cast": true, "power": 0.55, "dir_x": 0.1, "dir_z": 1.0, "distance": 11.0})
	castAcc := readUntilType(t, cA, websocket.MsgCastAccepted, 2*time.Second)
	// Observer B also sees Player A's cast & bobber position
	observerCast := readUntilType(t, cB, websocket.MsgCastAccepted, 2*time.Second)
	var observed struct {
		Standing bool `json:"standing_cast"`
		Station  int  `json:"station_id"`
	}
	if err := json.Unmarshal(observerCast, &observed); err != nil || !observed.Standing || observed.Station != 10 {
		t.Fatalf("observer did not see standing cast at lapak 10: %s", observerCast)
	}

	var castData struct {
		EncounterID string  `json:"encounter_id"`
		BobberX     float64 `json:"bobber_x"`
		BobberZ     float64 `json:"bobber_z"`
	}
	_ = json.Unmarshal(castAcc, &castData)
	if castData.EncounterID == "" {
		t.Fatalf("missing encounter_id in CAST_ACCEPTED")
	}

	// 3. Wait for authoritative BITE_EVENT on A and public bobber_bite FIGHT_EVENT on B
	biteRaw := readUntilType(t, cA, websocket.MsgBiteEvent, 3*time.Second)
	if !strings.Contains(string(biteRaw), castData.EncounterID) {
		t.Fatalf("expected BITE_EVENT matching encounter, got %s", string(biteRaw))
	}
	pubBiteOnB := readUntilType(t, cB, websocket.MsgFightEvent, 3*time.Second)
	if !strings.Contains(string(pubBiteOnB), "bobber_bite") {
		t.Fatalf("expected observer B to receive bobber_bite visual cue, got %s", string(pubBiteOnB))
	}

	// 4. Hook Setting
	writeWSEnv(t, cA, 1, websocket.MsgHookRequest, 5, map[string]any{"encounter_id": castData.EncounterID})
	hookRes := readUntilType(t, cA, websocket.MsgHookResult, 2*time.Second)
	if !strings.Contains(string(hookRes), `"hooked":true`) {
		t.Fatalf("expected successful hook set, got %s", string(hookRes))
	}

	// 5. Anti-cheat: Premature landing attempt while fish is still ~11m out must fail and record security strike!
	writeWSEnv(t, cA, 1, websocket.MsgLandingRequest, 6, map[string]any{"encounter_id": castData.EncounterID})
	landErr := readUntilType(t, cA, websocket.MsgError, 2*time.Second)
	if !strings.Contains(string(landErr), "ERR_LANDING_INVALID") {
		t.Fatalf("expected premature landing rejection, got %s", string(landErr))
	}
	if inst.Auditor.StrikeCount(idA) == 0 {
		t.Fatalf("expected premature distant landing attempt to be logged in security auditor")
	}

	// 6. Fight fish cleanly until can_land == true (play realistically: slack on surges, lift on mud dives)
	writeWSEnv(t, cA, 1, websocket.MsgDragUpdate, 7, map[string]any{"encounter_id": castData.EncounterID, "drag": 0.36})
	writeWSEnv(t, cA, 1, websocket.MsgReelAction, 8, map[string]any{"encounter_id": castData.EncounterID, "reel_rate": 0.65, "rod_angle": 56.0})

	deadline := time.Now().Add(18 * time.Second)
	canLand := false
	for time.Now().Before(deadline) {
		fsRaw := readUntilType(t, cA, websocket.MsgFightState, 2*time.Second)
		var fs struct {
			Tension    float64 `json:"tension"`
			FightPhase string  `json:"fight_phase"`
			CanLand    bool    `json:"can_land"`
		}
		_ = json.Unmarshal(fsRaw, &fs)
		if fs.Tension > 0.58 || fs.FightPhase == "initial_strike" || fs.FightPhase == "strong_pull" || fs.FightPhase == "recovery_burst" {
			writeWSEnv(t, cA, 1, websocket.MsgDragUpdate, 9, map[string]any{"encounter_id": castData.EncounterID, "drag": 0.28})
			writeWSEnv(t, cA, 1, websocket.MsgReelAction, 9, map[string]any{"encounter_id": castData.EncounterID, "reel_rate": 0.0, "rod_angle": 62.0})
		} else {
			writeWSEnv(t, cA, 1, websocket.MsgDragUpdate, 10, map[string]any{"encounter_id": castData.EncounterID, "drag": 0.42})
			writeWSEnv(t, cA, 1, websocket.MsgReelAction, 10, map[string]any{"encounter_id": castData.EncounterID, "reel_rate": 0.80, "rod_angle": 58.0})
		}
		if fs.CanLand {
			canLand = true
			break
		}
	}
	if !canLand {
		t.Fatalf("fish did not reach nettable landing distance within fight window")
	}

	// 7. Valid Landing -> Server finalizes catch, awards Gold/XP, updates Leaderboard!
	writeWSEnv(t, cA, 1, websocket.MsgLandingRequest, 11, map[string]any{"encounter_id": castData.EncounterID})
	landedRaw := readUntilType(t, cA, websocket.MsgLandingResult, 2*time.Second)
	var landed struct {
		SpeciesID   string  `json:"species_id"`
		WeightKg    float64 `json:"weight_kg"`
		GoldAwarded int64   `json:"gold_awarded"`
		GoldBalance int64   `json:"gold_balance"`
	}
	_ = json.Unmarshal(landedRaw, &landed)
	if landed.SpeciesID == "" || landed.WeightKg <= 0 || landed.GoldAwarded <= 0 || landed.GoldBalance <= 500 {
		t.Fatalf("invalid server-rolled landing result: %+v", landed)
	}

	lbRaw := readUntilType(t, cB, websocket.MsgLeaderboardUpdate, 2*time.Second)
	if !strings.Contains(string(lbRaw), idA) {
		t.Fatalf("expected observer B to receive LEADERBOARD_UPDATE containing winner A, got %s", string(lbRaw))
	}

	// Verify persisted catch & unlocked first_catch achievement via REST /api/v1/catches
	reqC, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/v1/catches", nil)
	reqC.Header.Set("Authorization", "Bearer "+tokA)
	respC, err := http.DefaultClient.Do(reqC)
	if err != nil || respC.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/catches failed: %v", err)
	}
	var catchesOut struct {
		Catches      []map[string]any `json:"catches"`
		Achievements []map[string]any `json:"achievements"`
	}
	decodeBody(t, respC, &catchesOut)
	if len(catchesOut.Catches) != 1 || len(catchesOut.Achievements) == 0 {
		t.Fatalf("expected 1 persisted catch and unlocked achievements, got %+v", catchesOut)
	}
}

func TestShopBaitCraftingSocialFriendsClanAndMonetizationSecurity(t *testing.T) {
	_, ts, wsURL := newFullGameplayTestServer(t)

	tokA, idA := mustGuest(t, ts.URL, "SultanEmpang")
	tokB, idB := mustGuest(t, ts.URL, "SobatMancing")
	tokSpam, idSpam := mustGuest(t, ts.URL, "SpammerUser")

	// 1. Google Play Billing server verification + replay protection
	sku := "com.galatama.vip_monthly"
	orderID := "GPA.3312-9988-7766-0001"
	mac := hmac.New(sha256.New, []byte("test-gplay-secret"))
	_, _ = mac.Write([]byte(orderID + ":" + sku))
	signedPurchaseTok := orderID + "." + hex.EncodeToString(mac.Sum(nil))

	// Forged receipt must fail
	forgedResp := postJSON(t, ts.URL+"/api/v1/billing/google/verify", tokA, map[string]any{
		"product_sku":    sku,
		"purchase_token": orderID + ".deadbeef",
	})
	if forgedResp.StatusCode == http.StatusOK {
		t.Fatalf("expected forged Google Play token rejection")
	}

	// Valid receipt grants +100 Diamonds & VIP Tier 1; replay does NOT double-grant!
	for i := 0; i < 2; i++ {
		okResp := postJSON(t, ts.URL+"/api/v1/billing/google/verify", tokA, map[string]any{
			"product_sku":    sku,
			"purchase_token": signedPurchaseTok,
		})
		if okResp.StatusCode != http.StatusOK {
			t.Fatalf("valid billing verify attempt %d failed: %d", i, okResp.StatusCode)
		}
		var bOut struct {
			Currencies struct {
				DiamondBalance int64 `json:"diamond_balance"`
			} `json:"currencies"`
			Profile struct {
				VIPTier int `json:"vip_tier"`
			} `json:"profile"`
		}
		decodeBody(t, okResp, &bOut)
		if bOut.Currencies.DiamondBalance != 100 || bOut.Profile.VIPTier != 1 {
			t.Fatalf("expected idempotent 100 diamonds & VIP tier 1 on attempt %d, got %+v", i, bOut)
		}
	}

	// 2. AdMob SSV Rewarded Video verification + anti-replay
	adTx := "admob_tx_9001"
	adMac := hmac.New(sha256.New, []byte("test-admob-secret"))
	_, _ = adMac.Write([]byte(idA + ":" + adTx + ":gold"))
	adSig := hex.EncodeToString(adMac.Sum(nil))

	for i := 0; i < 2; i++ {
		adResp := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
			"user_id":        idA,
			"transaction_id": adTx,
			"reward_type":    "gold",
			"signature":      adSig,
		})
		if adResp.StatusCode != http.StatusOK {
			t.Fatalf("admob ssv failed: %d", adResp.StatusCode)
		}
		var adOut struct {
			Currencies struct {
				GoldBalance int64 `json:"gold_balance"`
			} `json:"currencies"`
		}
		decodeBody(t, adResp, &adOut)
		if adOut.Currencies.GoldBalance != 575 {
			t.Fatalf("expected idempotent 575 gold after admob SSV, got %d", adOut.Currencies.GoldBalance)
		}
	}

	// 3. Buy rendered 3D cosmetic + bait ingredients, craft Galatama Oplosan, and equip both!
	buyCosmetic := postJSON(t, ts.URL+"/api/v1/shop/buy-equipment", tokA, map[string]any{
		"equipment_id":    "cosmetic_starlight_cyan",
		"currency":        "diamond",
		"idempotency_key": "buy_cosmetic_1",
	})
	if buyCosmetic.StatusCode != http.StatusOK {
		t.Fatalf("buy cosmetic starlight failed: %d", buyCosmetic.StatusCode)
	}
	eqCosmetic := postJSON(t, ts.URL+"/api/v1/inventory/equip", tokA, map[string]any{"equipment_id": "cosmetic_starlight_cyan"})
	if eqCosmetic.StatusCode != http.StatusOK {
		t.Fatalf("equip cosmetic failed: %d", eqCosmetic.StatusCode)
	}

	_ = postJSON(t, ts.URL+"/api/v1/shop/buy-ingredient", tokA, map[string]any{
		"ingredient_id":   "ing_pelet_halus",
		"quantity":        3,
		"idempotency_key": "buy_ing_1",
	})
	_ = postJSON(t, ts.URL+"/api/v1/shop/buy-ingredient", tokA, map[string]any{
		"ingredient_id":   "ing_essen_pandan",
		"quantity":        2,
		"idempotency_key": "buy_ing_2",
	})

	craftResp := postJSON(t, ts.URL+"/api/v1/baits/craft", tokA, map[string]any{
		"recipe_name":    "Pandan Babon Juara",
		"ingredients":    map[string]int{"ing_pelet_halus": 2, "ing_essen_pandan": 1},
		"target_species": "ikan_mas_babon",
		"save_recipe":    true,
	})
	if craftResp.StatusCode != http.StatusOK {
		t.Fatalf("craft oplosan failed: %d", craftResp.StatusCode)
	}
	var craftBody struct {
		CraftedBait struct {
			ItemID string `json:"item_id"`
		} `json:"crafted_bait"`
	}
	if err := json.NewDecoder(craftResp.Body).Decode(&craftBody); err != nil || !strings.HasPrefix(craftBody.CraftedBait.ItemID, "bait_oplosan_pandan_babon_juara_") {
		t.Fatalf("unexpected crafted bait item_id: %q (err=%v)", craftBody.CraftedBait.ItemID, err)
	}
	eqBait := postJSON(t, ts.URL+"/api/v1/inventory/equip-bait", tokA, map[string]any{"bait_id": craftBody.CraftedBait.ItemID})
	if eqBait.StatusCode != http.StatusOK {
		t.Fatalf("equip crafted oplosan failed: %d", eqBait.StatusCode)
	}

	// 4. Clans, Friends, Realtime Room Invitation, Chat & Server-Side Block Filtering
	clResp := postJSON(t, ts.URL+"/api/v1/clans", tokA, map[string]any{
		"tag":         "SBG",
		"name":        "Komunitas Galatama Subang",
		"description": "Pemburu Babon",
	})
	if clResp.StatusCode != http.StatusCreated {
		t.Fatalf("create clan failed: %d", clResp.StatusCode)
	}

	_ = postJSON(t, ts.URL+"/api/v1/friends/request", tokA, map[string]any{"target_user_id": idB})
	_ = postJSON(t, ts.URL+"/api/v1/friends/accept", tokB, map[string]any{"requester_user_id": idA})
	_ = postJSON(t, ts.URL+"/api/v1/friends/block", tokB, map[string]any{"target_user_id": idSpam})

	cA := dialWS(t, wsURL)
	cB := dialWS(t, wsURL)
	cSpam := dialWS(t, wsURL)
	authWS(t, cA, tokA, "")
	authWS(t, cB, tokB, "")
	authWS(t, cSpam, tokSpam, "")

	// Player A creates a Private Room and invites online friend Player B -> B receives live INVITATION_RECEIVED!
	privResp := postJSON(t, ts.URL+"/api/v1/rooms", tokA, map[string]any{"pond_id": "pond_bogor_vip", "room_type": "private"})
	var priv struct {
		Room struct {
			RoomID     string `json:"room_id"`
			InviteCode string `json:"invite_code"`
		} `json:"room"`
	}
	decodeBody(t, privResp, &priv)

	_ = joinWSByCode(t, cA, priv.Room.InviteCode, "")
	invResp := postJSON(t, ts.URL+"/api/v1/friends/invite", tokA, map[string]any{
		"friend_user_id": idB,
		"room_id":        priv.Room.RoomID,
	})
	if invResp.StatusCode != http.StatusOK {
		t.Fatalf("friend invite failed: %d", invResp.StatusCode)
	}
	invPush := readUntilType(t, cB, websocket.MsgInvitationRecv, 2*time.Second)
	if !strings.Contains(string(invPush), priv.Room.InviteCode) {
		t.Fatalf("expected INVITATION_RECEIVED with invite_code, got %s", string(invPush))
	}

	// Player B & Spammer join room; Spammer sends room chat -> A receives it, but B (who blocked Spammer!) does NOT!
	_ = joinWSByCode(t, cB, priv.Room.InviteCode, "")
	_ = joinWSByCode(t, cSpam, priv.Room.InviteCode, "")

	writeWSEnv(t, cSpam, 1, websocket.MsgChatMessage, 5, map[string]any{"channel": "room", "message": "Halo dari spammer"})
	_ = readUntilType(t, cA, websocket.MsgChatReceived, 2*time.Second)

	// Player A now sends chat -> Player B receives Player A's chat FIRST (proving Spammer's chat was filtered out for B!)
	time.Sleep(50 * time.Millisecond)
	writeWSEnv(t, cA, 1, websocket.MsgChatMessage, 6, map[string]any{"channel": "room", "message": "Mantap kawan SBG!"})
	chatOnB := readUntilType(t, cB, websocket.MsgChatReceived, 2*time.Second)
	if strings.Contains(string(chatOnB), "spammer") || !strings.Contains(string(chatOnB), "Mantap kawan SBG!") {
		t.Fatalf("expected blocked spammer chat filtered out for B, got %s", string(chatOnB))
	}

	// Moderation report endpoint
	repResp := postJSON(t, ts.URL+"/api/v1/chat/report", tokA, map[string]any{
		"reported_user_id": idSpam,
		"room_id":          priv.Room.RoomID,
		"message_excerpt":  "Halo dari spammer",
		"reason":           "spam",
	})
	if repResp.StatusCode != http.StatusOK {
		t.Fatalf("chat report failed: %d", repResp.StatusCode)
	}
}

func TestMidFightDisconnectReconnectAndTournamentQueue(t *testing.T) {
	_, ts, wsURL := newFullGameplayTestServer(t)

	tok, _ := mustGuest(t, ts.URL, "ReconnectMaster")

	// Allocate Tournament Room via dedicated Tournament Queue endpoint
	tqResp := postJSON(t, ts.URL+"/api/v1/matchmaking/tournament-queue", tok, map[string]any{
		"pond_id": "pond_cikole",
	})
	if tqResp.StatusCode != http.StatusOK {
		t.Fatalf("tournament queue failed: %d", tqResp.StatusCode)
	}
	var tqOut struct {
		Room struct {
			RoomID   string `json:"room_id"`
			RoomType string `json:"room_type"`
		} `json:"room"`
	}
	decodeBody(t, tqResp, &tqOut)
	if tqOut.Room.RoomType != "tournament" {
		t.Fatalf("expected tournament room from queue, got %+v", tqOut.Room)
	}

	c1 := dialWS(t, wsURL)
	authWS(t, c1, tok, "")
	writeWSEnv(t, c1, 1, websocket.MsgJoinRoom, 1, map[string]any{"mode": "direct", "room_id": tqOut.Room.RoomID})
	joinedRaw := readUntilType(t, c1, websocket.MsgRoomJoined, 2*time.Second)
	var jData struct {
		ResumeToken string `json:"resume_token"`
	}
	_ = json.Unmarshal(joinedRaw, &jData)
	_ = readUntilType(t, c1, websocket.MsgRoomSnapshot, 2*time.Second)

	// Sit at Lapak #3, attach bait onto hook, cast, wait for bite, hook the fish!
	writeWSEnv(t, c1, 1, websocket.MsgStationAction, 2, map[string]any{"action": "sit", "station_id": 3})
	_ = readUntilType(t, c1, websocket.MsgStationUpdated, 2*time.Second)

	writeWSEnv(t, c1, 1, websocket.MsgAttachBait, 3, map[string]any{"bait_id": "bait_pelet_standar", "bait_size": "medium"})
	_ = readUntilType(t, c1, websocket.MsgBaitAttached, 2*time.Second)

	writeWSEnv(t, c1, 1, websocket.MsgCastRequest, 4, map[string]any{"power": 0.45, "dir_x": 0.0, "dir_z": 1.0, "distance": 9.0})
	castRaw := readUntilType(t, c1, websocket.MsgCastAccepted, 2*time.Second)
	var castInfo struct {
		EncounterID string `json:"encounter_id"`
	}
	_ = json.Unmarshal(castRaw, &castInfo)

	_ = readUntilType(t, c1, websocket.MsgBiteEvent, 3*time.Second)
	writeWSEnv(t, c1, 1, websocket.MsgHookRequest, 4, map[string]any{"encounter_id": castInfo.EncounterID})
	_ = readUntilType(t, c1, websocket.MsgHookResult, 2*time.Second)
	_ = readUntilType(t, c1, websocket.MsgFightState, 2*time.Second)

	// Abruptly disconnect socket MID-FIGHT!
	_ = c1.Close()
	time.Sleep(150 * time.Millisecond)

	// Reconnect with ResumeToken -> must restore Lapak #3 AND active EncounterID + live FIGHT_STATE!
	c2 := dialWS(t, wsURL)
	authWS(t, c2, tok, jData.ResumeToken)
	writeWSEnv(t, c2, 1, websocket.MsgJoinRoom, 1, map[string]any{
		"mode":         "direct",
		"room_id":      tqOut.Room.RoomID,
		"resume_token": jData.ResumeToken,
	})
	reJoined := readUntilType(t, c2, websocket.MsgRoomJoined, 2*time.Second)
	if !strings.Contains(string(reJoined), `"reconnected":true`) || !strings.Contains(string(reJoined), `"station_id":3`) {
		t.Fatalf("expected reconnect at station 3, got %s", string(reJoined))
	}
	resumedFight := readUntilType(t, c2, websocket.MsgFightState, 2*time.Second)
	if !strings.Contains(string(resumedFight), castInfo.EncounterID) {
		t.Fatalf("expected active encounter %s preserved across reconnect, got %s", castInfo.EncounterID, string(resumedFight))
	}
}
