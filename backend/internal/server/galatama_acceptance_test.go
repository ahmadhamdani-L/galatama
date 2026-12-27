package server_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"galatama/backend/internal/fishing"
	"galatama/backend/internal/rules"
	"galatama/backend/internal/server"
	"galatama/backend/internal/websocket"
)

// TestAuthenticGalatamaAcceptanceSuite_Tests1To15 verifies every mandatory gameplay & rule requirement
// in Section 18 (Acceptance Tests 1 through 15) against a live authoritative server over HTTP + WebSocket.
func TestAuthenticGalatamaAcceptanceSuite_Tests1To15(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	inst := server.NewInstance(server.Options{
		RootCtx:        ctx,
		JWTSecret:      "galatama-authentic-rules-acceptance-secret",
		TickRateHz:     20,
		ReconnectGrace: 5 * time.Second,
		BiteDelayScale: 0.12, // Fast real encounter simulation without waiting 10s per cast
	})
	ts := httptest.NewServer(inst.Handler)
	defer ts.Close()
	wsURL := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"

	tokA, idA := mustGuest(t, ts.URL, "Lelouch_JKT")
	tokB, _ := mustGuest(t, ts.URL, "Budi_Witness")

	// Verify pond rule presets are published before joining (Section 1)
	rList, errG := http.Get(ts.URL + "/api/v1/rooms")
	if errG != nil || rList.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/rooms failed: %v", errG)
	}
	var roomsResp struct {
		PondRules map[string]rules.PondRules `json:"pond_rules"`
	}
	decodeBody(t, rList, &roomsResp)
	jktRules, ok := roomsResp.PondRules["pond_jakarta_lele"]
	if !ok || !jktRules.RequireMouthHook || !jktRules.RequireBarbless {
		t.Fatalf("expected pond_jakarta_lele rules before joining, got %+v", jktRules)
	}

	// Create room in Kolam Utama Galatama Lele Jakarta & connect both real players (Test 15)
	createResp := postJSON(t, ts.URL+"/api/v1/rooms", tokA, map[string]any{
		"pond_id":   "pond_jakarta_lele",
		"room_type": "public",
	})
	if createResp.StatusCode != http.StatusCreated {
		t.Fatalf("create room failed: %d", createResp.StatusCode)
	}
	var createdRoom struct {
		Room struct {
			RoomID string `json:"room_id"`
		} `json:"room"`
	}
	decodeBody(t, createResp, &createdRoom)
	roomID := createdRoom.Room.RoomID

	cA := dialWS(t, wsURL)
	authWS(t, cA, tokA, "")
	cB := dialWS(t, wsURL)
	authWS(t, cB, tokB, "")

	writeWSEnv(t, cA, 1, websocket.MsgJoinRoom, 1, map[string]any{"mode": "direct", "room_id": roomID})
	_ = readUntilType(t, cA, websocket.MsgRoomJoined, 2*time.Second)
	snapRaw := readUntilType(t, cA, websocket.MsgRoomSnapshot, 2*time.Second)
	if !strings.Contains(string(snapRaw), "GALATAMA LELE") {
		t.Fatalf("expected ROOM_SNAPSHOT to carry active pond rules, got %s", string(snapRaw))
	}

	writeWSEnv(t, cB, 1, websocket.MsgJoinRoom, 1, map[string]any{"mode": "direct", "room_id": roomID})
	_ = readUntilType(t, cB, websocket.MsgRoomJoined, 2*time.Second)
	_ = readUntilType(t, cB, websocket.MsgRoomSnapshot, 2*time.Second)

	// Sit at Lapak #23 (matching reference image!)
	writeWSEnv(t, cA, 1, websocket.MsgStationAction, 2, map[string]any{"action": "sit", "station_id": 23})
	_ = readUntilType(t, cA, websocket.MsgStationUpdated, 2*time.Second)

	// =========================================================================
	// TEST 1: Player prepares bait recipe, tests composition, and attaches to hook
	// =========================================================================
	// 1a. Casting without attaching bait MUST be rejected
	writeWSEnv(t, cA, 1, websocket.MsgCastRequest, 3, map[string]any{"power": 0.50, "dir_x": 0.0, "dir_z": 1.0})
	unbaitedErr := readUntilType(t, cA, websocket.MsgError, 2*time.Second)
	if !strings.Contains(string(unbaitedErr), "ERR_HOOK_NOT_BAITED") {
		t.Fatalf("Test 1 failed: expected ERR_HOOK_NOT_BAITED when hook has no bait, got %s", string(unbaitedErr))
	}

	// 1b. Test illegal Kroto recipe against pond_jakarta_lele rules via /api/v1/baits/test
	tResp := postJSON(t, ts.URL+"/api/v1/baits/test", tokA, map[string]any{
		"pond_id":      "pond_jakarta_lele",
		"ingredients":  map[string]int{"ing_pelet_halus": 2, "ing_kroto_kristal": 1},
		"liquid_ratio": 0.50,
	})
	var testIllegal struct {
		RuleCompliant bool `json:"rule_compliant"`
	}
	decodeBody(t, tResp, &testIllegal)
	if testIllegal.RuleCompliant {
		t.Fatalf("expected Kroto recipe to be flagged non-compliant in pond_jakarta_lele")
	}

	// 1c. Craft authentic Gurih Manis Soft Dough Lele recipe (Pelet + Tepung + Essen Lele + Vanili)
	cResp := postJSON(t, ts.URL+"/api/v1/baits/craft", tokA, map[string]any{
		"recipe_name":    "Racikan Juara Lele JKT",
		"ingredients":    map[string]int{"ing_pelet_halus": 2, "ing_tepung_pengikat": 1, "ing_essen_lele": 1, "ing_vanili_wangi": 1},
		"liquid_ratio":   0.50,
		"knead_level":    0.52,
		"bait_size":      "medium",
		"target_species": "lele_master",
		"save_recipe":    true,
	})
	if cResp.StatusCode != http.StatusOK {
		t.Fatalf("craft bait failed: %d", cResp.StatusCode)
	}
	var craftedResp struct {
		CraftedBait struct {
			ItemID   string `json:"item_id"`
			Quantity int    `json:"quantity"`
		} `json:"crafted_bait"`
		PhysicsProfile struct {
			AromaLabel   string `json:"aroma_label"`
			TextureClass string `json:"texture_class"`
			QualityTier  string `json:"quality_tier"`
		} `json:"physics_profile"`
	}
	decodeBody(t, cResp, &craftedResp)
	if craftedResp.PhysicsProfile.AromaLabel != "Gurih Manis" || craftedResp.PhysicsProfile.QualityTier != "specialized" {
		t.Fatalf("Test 1 failed: expected Gurih Manis specialized bait, got %+v", craftedResp.PhysicsProfile)
	}
	customBaitID := craftedResp.CraftedBait.ItemID

	// 1d. Attach crafted bait to hook -> synchronized BAIT_ATTACHED to both A and B
	writeWSEnv(t, cA, 1, websocket.MsgAttachBait, 4, map[string]any{"bait_id": customBaitID, "bait_size": "medium"})
	baitAttA := readUntilType(t, cA, websocket.MsgBaitAttached, 2*time.Second)
	baitAttB := readUntilType(t, cB, websocket.MsgBaitAttached, 2*time.Second)
	if !strings.Contains(string(baitAttA), customBaitID) || !strings.Contains(string(baitAttB), customBaitID) {
		t.Fatalf("Test 1/15 failed: expected BAIT_ATTACHED on both players")
	}

	// =========================================================================
	// TESTS 2, 3, 4 & 5: Short, Medium, and Long casts land at calculated positions
	// =========================================================================
	castAndMeasure := func(power float64, seq uint64, cancelAfter bool) (distM float64, zone, encID string) {
		writeWSEnv(t, cA, 1, websocket.MsgCastRequest, seq, map[string]any{"power": power, "dir_x": 0.0, "dir_z": 1.0, "angle_deg": 42.0})
		rawA := readUntilType(t, cA, websocket.MsgCastAccepted, 2*time.Second)
		rawB := readUntilType(t, cB, websocket.MsgCastAccepted, 2*time.Second)
		var ca, cb struct {
			EncounterID string  `json:"encounter_id"`
			BobberX     float64 `json:"bobber_x"`
			BobberZ     float64 `json:"bobber_z"`
			DistanceM   float64 `json:"distance_m"`
			Zone        string  `json:"zone"`
		}
		_ = json.Unmarshal(rawA, &ca)
		_ = json.Unmarshal(rawB, &cb)
		if ca.BobberX != cb.BobberX || ca.BobberZ != cb.BobberZ {
			t.Fatalf("Test 5/15 failed: bobber position mismatch between clients A and B")
		}
		if cancelAfter {
			writeWSEnv(t, cA, 1, websocket.MsgCastCancel, seq+1, map[string]any{})
			_ = readUntilType(t, cA, websocket.MsgFightEvent, 2*time.Second)
			writeWSEnv(t, cA, 1, websocket.MsgAttachBait, seq+2, map[string]any{"bait_id": "bait_pelet_standar", "bait_size": "medium"})
			_ = readUntilType(t, cA, websocket.MsgBaitAttached, 2*time.Second)
		}
		return ca.DistanceM, ca.Zone, ca.EncounterID
	}

	shortDist, shortZone, _ := castAndMeasure(0.20, 10, true)
	midDist, midZone, _ := castAndMeasure(0.52, 20, true)
	longDist, longZone, activeEnc := castAndMeasure(0.88, 30, false)

	if shortZone != "near_shore" || midZone != "mid_zone" || longZone != "far_deep" {
		t.Fatalf("Tests 2-4 failed: expected near_shore/mid_zone/far_deep, got %s (%.1fm), %s (%.1fm), %s (%.1fm)",
			shortZone, shortDist, midZone, midDist, longZone, longDist)
	}
	if !(shortDist < midDist && midDist < longDist) {
		t.Fatalf("Test 5 failed: distances must strictly increase with power: %.2f < %.2f < %.2f", shortDist, midDist, longDist)
	}

	// =========================================================================
	// TEST 6 & TEST 7: Fish approaches without biting (rejection), then bites & player fails hook set
	// =========================================================================
	rm, ok := inst.Matchmaking.GetRoom(roomID)
	if !ok {
		t.Fatalf("active room not found")
	}
	// Force first pass rejection on activeEnc so fish approaches, investigates, and rejects bait!
	rm.InspectOrMutateEncounterForTest(idA, func(enc *fishing.Encounter) {
		enc.PendingRejection = true
		enc.BiteAt = time.Now().Add(250 * time.Millisecond)
		enc.BiteExpiresAt = enc.BiteAt.Add(900 * time.Millisecond)
	})
	rejCue := readUntilType(t, cA, websocket.MsgFeedingCue, 2*time.Second)
	for !strings.Contains(string(rejCue), "fish_rejected_bait") {
		rejCue = readUntilType(t, cA, websocket.MsgFeedingCue, 2*time.Second)
	}

	// Now let the next fish bite, and deliberately fail hook-setting (Test 7: premature/missed strike)
	_ = readUntilType(t, cA, websocket.MsgBiteEvent, 3*time.Second)
	rm.InspectOrMutateEncounterForTest(idA, func(enc *fishing.Encounter) {
		// Simulate expired window before player reacts
		enc.BiteExpiresAt = time.Now().Add(-20 * time.Millisecond)
	})
	writeWSEnv(t, cA, 1, websocket.MsgHookRequest, 35, map[string]any{"encounter_id": activeEnc})
	missedHook := readUntilType(t, cA, websocket.MsgHookResult, 2*time.Second)
	if !strings.Contains(string(missedHook), `"hooked":false`) {
		t.Fatalf("Test 7 failed: expected failed hook setting, got %s", string(missedHook))
	}

	// =========================================================================
	// TESTS 8, 9, 10 & 14: Mouth-hooked fish fought, landed, validated, and scored!
	// =========================================================================
	writeWSEnv(t, cA, 1, websocket.MsgAttachBait, 40, map[string]any{"bait_id": customBaitID, "bait_size": "medium"})
	_ = readUntilType(t, cA, websocket.MsgBaitAttached, 2*time.Second)
	_, _, mouthEncID := castAndMeasure(0.55, 41, false)

	_ = readUntilType(t, cA, websocket.MsgBiteEvent, 3*time.Second)
	// Strike cleanly inside sweet-spot window -> MOUTH HOOK (Test 8)
	rm.InspectOrMutateEncounterForTest(idA, func(enc *fishing.Encounter) {
		now := time.Now()
		enc.BiteAt = now.Add(-300 * time.Millisecond)
		enc.BiteExpiresAt = now.Add(1500 * time.Millisecond)
	})
	writeWSEnv(t, cA, 1, websocket.MsgHookRequest, 42, map[string]any{"encounter_id": mouthEncID})
	mouthHookRaw := readUntilType(t, cA, websocket.MsgHookResult, 2*time.Second)
	if !strings.Contains(string(mouthHookRaw), `"hook_location":"mouth"`) || !strings.Contains(string(mouthHookRaw), `"foul_hooked":false`) {
		t.Fatalf("Test 8 failed: expected clean mouth hook, got %s", string(mouthHookRaw))
	}

	// Bring fish to nettable distance & land (Tests 9, 10, 14)
	rm.InspectOrMutateEncounterForTest(idA, func(enc *fishing.Encounter) {
		enc.FishDistanceM = 1.8
		enc.FishStamina = 10.0
	})
	// Client maliciously tries to inject fake 999kg weight in payload — server ignores unknown fields and uses authoritative roll (Test 14)!
	writeWSEnv(t, cA, 1, websocket.MsgLandingRequest, 43, map[string]any{
		"encounter_id":  mouthEncID,
		"weight_kg":     999.99,
		"hook_location": "mouth",
	})
	validLandRaw := readUntilType(t, cA, websocket.MsgLandingResult, 2*time.Second)
	_ = readUntilType(t, cB, websocket.MsgLandingResult, 2*time.Second)
	var validLand struct {
		IsValidCatch     bool    `json:"is_valid_catch"`
		HookLocation     string  `json:"hook_location"`
		ValidationStatus string  `json:"validation_status"`
		WeightKg         float64 `json:"weight_kg"`
		GoldAwarded      int64   `json:"gold_awarded"`
		GoldBalance      int64   `json:"gold_balance"`
		ReleasedAlive    bool    `json:"released_alive"`
	}
	_ = json.Unmarshal(validLandRaw, &validLand)
	if !validLand.IsValidCatch || validLand.HookLocation != "mouth" || validLand.WeightKg > 25.0 || validLand.GoldAwarded <= 0 || !validLand.ReleasedAlive {
		t.Fatalf("Tests 9/10/14 failed: unexpected valid mouth landing payload: %+v", validLand)
	}
	lbAfterValid := readUntilType(t, cA, websocket.MsgLeaderboardUpdate, 2*time.Second)
	if !strings.Contains(string(lbAfterValid), "Lelouch_JKT") {
		t.Fatalf("Test 10 failed: valid mouth-hooked catch missing from leaderboard: %s", string(lbAfterValid))
	}
	goldAfterValid := validLand.GoldBalance

	// =========================================================================
	// TESTS 11 & 12: Fish foul-hooked in BODY is rejected — 0 Gold, 0 Points, NOT in Leaderboard!
	// =========================================================================
	writeWSEnv(t, cA, 1, websocket.MsgAttachBait, 50, map[string]any{"bait_id": customBaitID, "bait_size": "medium"})
	_ = readUntilType(t, cA, websocket.MsgBaitAttached, 2*time.Second)
	_, _, foulEncID := castAndMeasure(0.55, 51, false)
	_ = readUntilType(t, cA, websocket.MsgBiteEvent, 3*time.Second)

	writeWSEnv(t, cA, 1, websocket.MsgHookRequest, 52, map[string]any{"encounter_id": foulEncID})
	_ = readUntilType(t, cA, websocket.MsgHookResult, 2*time.Second)

	// Force body foul-hook with a heavier fish (+5.0 kg over valid catch) to prove even a heavier foul-hooked fish NEVER enters leaderboard!
	foulWeightKg := validLand.WeightKg + 5.0
	rm.InspectOrMutateEncounterForTest(idA, func(enc *fishing.Encounter) {
		enc.HookLocation = rules.HookBody
		enc.FishWeightKg = foulWeightKg
		enc.Rolled.WeightKg = foulWeightKg
		enc.FishDistanceM = 1.6
	})
	writeWSEnv(t, cA, 1, websocket.MsgLandingRequest, 53, map[string]any{"encounter_id": foulEncID})
	_ = readUntilType(t, cA, websocket.MsgRuleViolation, 2*time.Second)
	foulLandRaw := readUntilType(t, cA, websocket.MsgLandingResult, 2*time.Second)
	var foulLand struct {
		IsValidCatch     bool    `json:"is_valid_catch"`
		HookLocation     string  `json:"hook_location"`
		ValidationStatus string  `json:"validation_status"`
		GoldAwarded      int64   `json:"gold_awarded"`
		XPAwarded        int     `json:"xp_awarded"`
		GoldBalance      int64   `json:"gold_balance"`
		ReleasedAlive    bool    `json:"released_alive"`
	}
	_ = json.Unmarshal(foulLandRaw, &foulLand)
	if foulLand.IsValidCatch || foulLand.HookLocation != "body" || foulLand.ValidationStatus != "INVALID_FOUL_HOOK" || foulLand.GoldAwarded != 0 || foulLand.XPAwarded != 0 || foulLand.GoldBalance != goldAfterValid || !foulLand.ReleasedAlive {
		t.Fatalf("Test 11 failed: foul-hooked fish in body must yield 0 gold/xp and invalid status, got %+v", foulLand)
	}

	// Request authoritative ROOM_SNAPSHOT to verify leaderboard still has ONLY 1 valid catch (NOT foulWeightKg foul hook!)
	writeWSEnv(t, cA, 1, websocket.MsgRoomReady, 54, map[string]any{})
	snapAfterFoul := readUntilType(t, cA, websocket.MsgRoomSnapshot, 2*time.Second)
	var snapCheck struct {
		Leaderboard []struct {
			BestFishKg float64 `json:"best_fish_kg"`
		} `json:"leaderboard"`
	}
	_ = json.Unmarshal(snapAfterFoul, &snapCheck)
	for _, e := range snapCheck.Leaderboard {
		if e.BestFishKg > validLand.WeightKg+0.01 {
			t.Fatalf("Test 12 CRITICAL FAILURE: foul-hooked %.2fkg fish leaked into official leaderboard (valid was %.3fkg)! %+v", foulWeightKg, validLand.WeightKg, snapCheck.Leaderboard)
		}
	}

	// =========================================================================
	// TEST 13: Fish escapes before landing when hook integrity fails during fight
	// =========================================================================
	writeWSEnv(t, cA, 1, websocket.MsgAttachBait, 60, map[string]any{"bait_id": "bait_pelet_standar", "bait_size": "medium"})
	_ = readUntilType(t, cA, websocket.MsgBaitAttached, 2*time.Second)
	_, _, escEncID := castAndMeasure(0.50, 61, false)
	_ = readUntilType(t, cA, websocket.MsgBiteEvent, 3*time.Second)
	writeWSEnv(t, cA, 1, websocket.MsgHookRequest, 62, map[string]any{"encounter_id": escEncID})
	_ = readUntilType(t, cA, websocket.MsgHookResult, 2*time.Second)

	rm.InspectOrMutateEncounterForTest(idA, func(enc *fishing.Encounter) {
		enc.ReelRate = 0.0
		enc.DragConfiguration = 0.10
		enc.HookIntegrity = 0.01
		enc.LineTension = 0.02
		enc.SlackSec = 1.5
	})
	escEv := readUntilType(t, cA, websocket.MsgFightEvent, 2*time.Second)
	for !strings.Contains(string(escEv), "fish_escaped") {
		escEv = readUntilType(t, cA, websocket.MsgFightEvent, 2*time.Second)
	}
}
