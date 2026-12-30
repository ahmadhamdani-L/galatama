package server_test

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/server"
)

func TestDuel1v1SeasonResetAdminDashboardAndLiveOps(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	adminKey := "liveops-admin-secret-123"
	inst := server.NewInstance(server.Options{
		RootCtx:        ctx,
		JWTSecret:      "unit-test-super-secret-32-bytes-minimum!!",
		AdminAPIKey:    adminKey,
		AdMobSecret:    "admob-unit-test-secret",
		AdMobAdUnitID:  "ca-app-pub-6953774620667597/8029475623,ca-app-pub-6953774620667597/1063083340",
		TickRateHz:     15,
		ReconnectGrace: 10 * time.Second,
		BiteDelayScale: 0.05,
	})
	ts := httptest.NewServer(inst.Handler)
	defer ts.Close()

	tokA, idA := registerGuestUser(t, ts.URL, "DuelistAlpha")
	tokB, idB := registerGuestUser(t, ts.URL, "DuelistBeta")

	// 1. Create a 1v1 Duel room and verify max_players=2 & invite code generated
	createBody, _ := json.Marshal(map[string]any{
		"pond_id":   "pond_jakarta_lele",
		"room_type": "duel_1v1",
	})
	reqC, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/rooms", bytes.NewReader(createBody))
	reqC.Header.Set("Authorization", "Bearer "+tokA)
	reqC.Header.Set("Content-Type", "application/json")
	respC, err := http.DefaultClient.Do(reqC)
	if err != nil {
		t.Fatalf("create duel room: %v", err)
	}
	defer respC.Body.Close()
	if respC.StatusCode != http.StatusCreated {
		t.Fatalf("expected 201 for duel_1v1 create, got %d", respC.StatusCode)
	}
	var createRes struct {
		Room struct {
			RoomID     string `json:"room_id"`
			RoomType   string `json:"room_type"`
			MaxPlayers int    `json:"max_players"`
			InviteCode string `json:"invite_code"`
		} `json:"room"`
	}
	_ = json.NewDecoder(respC.Body).Decode(&createRes)
	if createRes.Room.RoomType != "duel_1v1" || createRes.Room.MaxPlayers != 2 || createRes.Room.InviteCode == "" {
		t.Fatalf("unexpected duel room response: %+v", createRes.Room)
	}

	// 2. Push notification token registration + Client Telemetry & Crash reporting
	pushBody, _ := json.Marshal(map[string]any{
		"platform":    "android",
		"token":       "fcm_test_token_1234567890abcdef",
		"locale":      "id",
		"app_version": "1.1.0",
	})
	reqP, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/devices/push-token", bytes.NewReader(pushBody))
	reqP.Header.Set("Authorization", "Bearer "+tokA)
	reqP.Header.Set("Content-Type", "application/json")
	respP, err := http.DefaultClient.Do(reqP)
	if err != nil || respP.StatusCode != http.StatusOK {
		t.Fatalf("register push token failed: err=%v status=%v", err, respP)
	}
	respP.Body.Close()

	telBody, _ := json.Marshal(map[string]any{
		"events": []map[string]any{
			{"category": "funnel", "event_name": "first_cast", "platform": "android"},
			{"category": "error", "event_name": "client_error", "error_message": "Null shader uniform"},
		},
	})
	reqT, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/telemetry/events", bytes.NewReader(telBody))
	reqT.Header.Set("Authorization", "Bearer "+tokA)
	reqT.Header.Set("Content-Type", "application/json")
	respT, err := http.DefaultClient.Do(reqT)
	if err != nil || respT.StatusCode != http.StatusAccepted {
		t.Fatalf("telemetry ingest failed: err=%v status=%v", err, respT)
	}
	respT.Body.Close()

	// 3. Seed a valid catch for player A so they qualify for end-of-season rank rewards, then trigger season reset via Admin API
	_, _, _, _, err = inst.Store.RecordLandedCatch(ctx, database.FishingAttempt{
		EncounterID: "enc_s1_a",
		UserID:      idA,
		PondID:      "pond_jakarta_lele",
		SpeciesID:   "lele_master",
		Outcome:     "landed",
	}, database.CatchRecord{
		EncounterID:  "enc_s1_a",
		UserID:       idA,
		PondID:       "pond_jakarta_lele",
		SpeciesID:    "lele_master",
		SpeciesName:  "Lele Babon",
		WeightKg:     7.2,
		HookLocation: "mouth",
		IsValidCatch: true,
		GoldAwarded:  100,
		XPAwarded:    500,
		CaughtAt:     time.Now().UTC(),
	}, "catch_s1_a")
	if err != nil {
		t.Fatalf("seed catch: %v", err)
	}

	// Admin endpoints reject missing/wrong X-Admin-Key
	respUnauth, _ := http.Get(ts.URL + "/api/v1/admin/overview")
	if respUnauth.StatusCode != http.StatusForbidden {
		t.Fatalf("expected 403 without X-Admin-Key, got %d", respUnauth.StatusCode)
	}
	respUnauth.Body.Close()

	// Admin HTML dashboard loads
	respHTML, err := http.Get(ts.URL + "/admin")
	if err != nil || respHTML.StatusCode != http.StatusOK || !strings.Contains(respHTML.Header.Get("Content-Type"), "text/html") {
		t.Fatalf("GET /admin failed: err=%v status=%v", err, respHTML)
	}
	respHTML.Body.Close()

	// Trigger Admin Season Reset
	reqReset, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/admin/season/reset", bytes.NewReader([]byte(`{"next_season_name":"Musim Nusantara 2"}`)))
	reqReset.Header.Set("X-Admin-Key", adminKey)
	reqReset.Header.Set("Content-Type", "application/json")
	respReset, err := http.DefaultClient.Do(reqReset)
	if err != nil || respReset.StatusCode != http.StatusOK {
		t.Fatalf("season reset failed: err=%v status=%v", err, respReset)
	}
	var resetBody struct {
		Archived struct {
			SeasonID       string `json:"season_id"`
			PlayersAwarded int    `json:"players_awarded"`
		} `json:"archived_season"`
		Current struct {
			SeasonID   string `json:"season_id"`
			SeasonName string `json:"season_name"`
		} `json:"current_season"`
	}
	_ = json.NewDecoder(respReset.Body).Decode(&resetBody)
	respReset.Body.Close()
	if resetBody.Archived.PlayersAwarded < 1 || resetBody.Current.SeasonName != "Musim Nusantara 2" {
		t.Fatalf("unexpected season reset result: %+v", resetBody)
	}

	// Player A claims end-of-season reward once, second claim returns 409 Conflict
	claimBody, _ := json.Marshal(map[string]any{"season_id": resetBody.Archived.SeasonID})
	reqClaim1, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/season/claim-reward", bytes.NewReader(claimBody))
	reqClaim1.Header.Set("Authorization", "Bearer "+tokA)
	reqClaim1.Header.Set("Content-Type", "application/json")
	respClaim1, err := http.DefaultClient.Do(reqClaim1)
	if err != nil || respClaim1.StatusCode != http.StatusOK {
		t.Fatalf("first season reward claim failed: err=%v status=%v", err, respClaim1)
	}
	respClaim1.Body.Close()

	reqClaim2, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/season/claim-reward", bytes.NewReader(claimBody))
	reqClaim2.Header.Set("Authorization", "Bearer "+tokA)
	reqClaim2.Header.Set("Content-Type", "application/json")
	respClaim2, _ := http.DefaultClient.Do(reqClaim2)
	if respClaim2.StatusCode != http.StatusConflict {
		t.Fatalf("expected 409 on double season claim, got %d", respClaim2.StatusCode)
	}
	respClaim2.Body.Close()

	// 4. Chat report + Admin moderation resolve + Ban & Unban enforcement
	repBody, _ := json.Marshal(map[string]any{
		"reported_user_id": idB,
		"room_id":          createRes.Room.RoomID,
		"message_excerpt":  "toxic test msg",
		"reason":           "spam",
	})
	reqRep, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/chat/report", bytes.NewReader(repBody))
	reqRep.Header.Set("Authorization", "Bearer "+tokA)
	reqRep.Header.Set("Content-Type", "application/json")
	respRep, err := http.DefaultClient.Do(reqRep)
	if err != nil || respRep.StatusCode != http.StatusOK {
		t.Fatalf("chat report failed: err=%v status=%v", err, respRep)
	}
	respRep.Body.Close()

	// Ban player B via Admin API -> player B's /api/v1/me must immediately return 403 ERR_SUSPENDED
	reqBan, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/admin/players/"+idB+"/ban", bytes.NewReader([]byte(`{"reason":"toxicity"}`)))
	reqBan.Header.Set("X-Admin-Key", adminKey)
	reqBan.Header.Set("Content-Type", "application/json")
	respBan, err := http.DefaultClient.Do(reqBan)
	if err != nil || respBan.StatusCode != http.StatusOK {
		t.Fatalf("admin ban failed: err=%v status=%v", err, respBan)
	}
	respBan.Body.Close()

	reqMeB, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/v1/me", nil)
	reqMeB.Header.Set("Authorization", "Bearer "+tokB)
	respMeB, _ := http.DefaultClient.Do(reqMeB)
	if respMeB.StatusCode != http.StatusForbidden {
		t.Fatalf("expected banned user /me to return 403, got %d", respMeB.StatusCode)
	}
	respMeB.Body.Close()

	// Unban player B -> /api/v1/me returns 200 again
	reqUnban, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/admin/players/"+idB+"/unban", nil)
	reqUnban.Header.Set("X-Admin-Key", adminKey)
	respUnban, err := http.DefaultClient.Do(reqUnban)
	if err != nil || respUnban.StatusCode != http.StatusOK {
		t.Fatalf("admin unban failed: err=%v status=%v", err, respUnban)
	}
	respUnban.Body.Close()

	reqMeB2, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/v1/me", nil)
	reqMeB2.Header.Set("Authorization", "Bearer "+tokB)
	respMeB2, _ := http.DefaultClient.Do(reqMeB2)
	if respMeB2.StatusCode != http.StatusOK {
		t.Fatalf("expected unbanned user /me to return 200, got %d", respMeB2.StatusCode)
	}
	respMeB2.Body.Close()

	// Verify Admin Overview & Telemetry aggregate our data
	reqOv, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/v1/admin/overview", nil)
	reqOv.Header.Set("X-Admin-Key", adminKey)
	respOv, err := http.DefaultClient.Do(reqOv)
	if err != nil || respOv.StatusCode != http.StatusOK {
		t.Fatalf("admin overview failed: err=%v status=%v", err, respOv)
	}
	var ov map[string]any
	_ = json.NewDecoder(respOv.Body).Decode(&ov)
	respOv.Body.Close()
	if int(ov["push_devices"].(float64)) < 1 || int(ov["client_errors_total"].(float64)) < 1 || int(ov["open_chat_reports"].(float64)) < 1 {
		t.Fatalf("unexpected admin overview telemetry: %+v", ov)
	}

	// 5. Verify AdMob SSV unit mismatch rejection & custom_data=ticket_progress acceptance
	respBadUnit, _ := http.Get(ts.URL + "/api/v1/ads/admob/ssv?ad_unit=9999999999&transaction_id=tx_bad&user_id=" + idA + "&custom_data=ticket_progress&signature=deadbeef")
	if respBadUnit.StatusCode != http.StatusUnauthorized {
		t.Fatalf("expected 401 on wrong AdMob ad_unit, got %d", respBadUnit.StatusCode)
	}
	respBadUnit.Body.Close()

	validSig := signAdMobTest("admob-unit-test-secret", idA, "tx_unit_ok_1", "ticket_progress")
	respGoodUnit, err := http.Get(ts.URL + "/api/v1/ads/admob/ssv?ad_unit=8029475623&transaction_id=tx_unit_ok_1&user_id=" + idA + "&custom_data=ticket_progress&signature=" + validSig)
	if err != nil || respGoodUnit.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on matching AdMob unit suffix 8029475623, err=%v status=%v", err, respGoodUnit)
	}
	respGoodUnit.Body.Close()
	validSig2 := signAdMobTest("admob-unit-test-secret", idA, "tx_unit_ok_2", "double_catch_gold")
	respGoodUnit2, err := http.Get(ts.URL + "/api/v1/ads/admob/ssv?ad_unit=1063083340&transaction_id=tx_unit_ok_2&user_id=" + idA + "&custom_data=double_catch_gold&signature=" + validSig2)
	if err != nil || respGoodUnit2.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on second comma-separated AdMob unit suffix 1063083340, err=%v status=%v", err, respGoodUnit2)
	}
	respGoodUnit2.Body.Close()
}
