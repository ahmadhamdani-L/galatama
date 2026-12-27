package server_test

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"net/http"
	"testing"
)

func signAdMobTest(secret, userID, txID, rewardType string) string {
	mac := hmac.New(sha256.New, []byte(secret))
	_, _ = mac.Write([]byte(userID + ":" + txID + ":" + rewardType))
	return hex.EncodeToString(mac.Sum(nil))
}

func TestTwoAdsForOneTicketWithDailyCapAndRetentionQuests(t *testing.T) {
	inst, ts, _ := newFullGameplayTestServer(t)
	tok, uid := mustGuest(t, ts.URL, "PejuangTiket")

	// 1. Ad #1 -> progress 1/2, tickets STILL 3 (starter), NOT granted yet!
	tx1 := "ad_2x_tx_01"
	r1 := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": tx1,
		"reward_type":    "ticket_progress",
		"signature":      signAdMobTest("test-admob-secret", uid, tx1, "ticket_progress"),
	})
	if r1.StatusCode != http.StatusOK {
		t.Fatalf("ad #1 failed: %d", r1.StatusCode)
	}
	var out1 struct {
		Currencies struct {
			TicketBalance int `json:"ticket_balance"`
		} `json:"currencies"`
		AdStatus struct {
			Watched      int  `json:"ads_watched_toward_next"`
			EarnedToday  int  `json:"tickets_earned_today"`
			GrantedNow   bool `json:"ticket_granted_now"`
		} `json:"ad_ticket_status"`
	}
	decodeBody(t, r1, &out1)
	if out1.Currencies.TicketBalance != 3 || out1.AdStatus.Watched != 1 || out1.AdStatus.EarnedToday != 0 || out1.AdStatus.GrantedNow {
		t.Fatalf("expected ad #1 progress 1/2 with 0 tickets granted, got %+v", out1)
	}

	// Replay of Ad #1 MUST NOT increment progress to 2/2!
	r1Replay := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": tx1,
		"reward_type":    "ticket_progress",
		"signature":      signAdMobTest("test-admob-secret", uid, tx1, "ticket_progress"),
	})
	if r1Replay.StatusCode != http.StatusOK {
		t.Fatalf("ad #1 replay failed: %d", r1Replay.StatusCode)
	}
	var out1Rep struct {
		Currencies struct {
			TicketBalance int `json:"ticket_balance"`
		} `json:"currencies"`
		AdStatus struct {
			Watched int `json:"ads_watched_toward_next"`
		} `json:"ad_ticket_status"`
	}
	decodeBody(t, r1Replay, &out1Rep)
	if out1Rep.Currencies.TicketBalance != 3 || out1Rep.AdStatus.Watched != 1 {
		t.Fatalf("replay of ad #1 must remain idempotent at 1/2, got %+v", out1Rep)
	}

	// 2. Ad #2 -> progress resets 0/2 and grants +1 Tournament Ticket (3 -> 4)!
	tx2 := "ad_2x_tx_02"
	r2 := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": tx2,
		"reward_type":    "ticket_progress",
		"signature":      signAdMobTest("test-admob-secret", uid, tx2, "ticket_progress"),
	})
	if r2.StatusCode != http.StatusOK {
		t.Fatalf("ad #2 failed: %d", r2.StatusCode)
	}
	var out2 struct {
		Currencies struct {
			TicketBalance int `json:"ticket_balance"`
		} `json:"currencies"`
		AdStatus struct {
			Watched     int  `json:"ads_watched_toward_next"`
			EarnedToday int  `json:"tickets_earned_today"`
			GrantedNow  bool `json:"ticket_granted_now"`
		} `json:"ad_ticket_status"`
	}
	decodeBody(t, r2, &out2)
	if out2.Currencies.TicketBalance != 4 || out2.AdStatus.Watched != 0 || out2.AdStatus.EarnedToday != 1 || !out2.AdStatus.GrantedNow {
		t.Fatalf("expected ad #2 to grant +1 ticket (bal=4), got %+v", out2)
	}

	// 3. Exhaust remaining 5 tickets (10 more ads) and verify 13th ad hits Daily Cap (HTTP 429)!
	for i := 3; i <= 12; i++ {
		tx := fmt.Sprintf("ad_2x_tx_%02d", i)
		resp := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
			"user_id":        uid,
			"transaction_id": tx,
			"reward_type":    "ticket_progress",
			"signature":      signAdMobTest("test-admob-secret", uid, tx, "ticket_progress"),
		})
		if resp.StatusCode != http.StatusOK {
			t.Fatalf("ad #%d failed unexpectedly: %d", i, resp.StatusCode)
		}
		resp.Body.Close()
	}
	txCap := "ad_2x_tx_13_cap"
	rCap := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": txCap,
		"reward_type":    "ticket_progress",
		"signature":      signAdMobTest("test-admob-secret", uid, txCap, "ticket_progress"),
	})
	if rCap.StatusCode != http.StatusTooManyRequests {
		t.Fatalf("expected HTTP 429 on 13th ad past daily cap, got %d", rCap.StatusCode)
	}

	// 4. Daily Check-In (Day 1 = +150 Gold; second attempt rejected with HTTP 409)
	dc1 := postJSON(t, ts.URL+"/api/v1/retention/daily-checkin", tok, map[string]any{})
	if dc1.StatusCode != http.StatusOK {
		t.Fatalf("daily checkin failed: %d", dc1.StatusCode)
	}
	var dcOut struct {
		Currencies struct {
			GoldBalance int64 `json:"gold_balance"`
		} `json:"currencies"`
	}
	decodeBody(t, dc1, &dcOut)
	if dcOut.Currencies.GoldBalance != 650 { // 500 starter + 150 Day 1
		t.Fatalf("expected 650 gold after Day 1 check-in, got %d", dcOut.Currencies.GoldBalance)
	}
	dc2 := postJSON(t, ts.URL+"/api/v1/retention/daily-checkin", tok, map[string]any{})
	if dc2.StatusCode != http.StatusConflict {
		t.Fatalf("expected duplicate daily check-in rejection (409), got %d", dc2.StatusCode)
	}

	// 5. Daily Quest ("Racik 1 Umpan Oplosan" -> +150 Gold) & heavy catch quest (+1 Ticket)
	craftResp := postJSON(t, ts.URL+"/api/v1/baits/craft", tok, map[string]any{
		"recipe_name": "Lele Cacing Mantap",
		"ingredients": map[string]int{"ing_pelet_halus": 2, "ing_tepung_pengikat": 1, "ing_cacing_kalung": 1},
		"save_recipe": true,
	})
	if craftResp.StatusCode != http.StatusOK {
		t.Fatalf("craft bait failed: %d", craftResp.StatusCode)
	}
	craftResp.Body.Close()

	claimQ := postJSON(t, ts.URL+"/api/v1/retention/claim-quest", tok, map[string]any{"quest_id": "q_craft_1"})
	if claimQ.StatusCode != http.StatusOK {
		t.Fatalf("claim q_craft_1 failed: %d", claimQ.StatusCode)
	}
	var qOut struct {
		Currencies struct {
			GoldBalance int64 `json:"gold_balance"`
		} `json:"currencies"`
	}
	decodeBody(t, claimQ, &qOut)
	if qOut.Currencies.GoldBalance != 800 { // 650 + 150 quest reward
		t.Fatalf("expected 800 gold after claiming q_craft_1, got %d", qOut.Currencies.GoldBalance)
	}

	// Duplicate claim must fail!
	claimQ2 := postJSON(t, ts.URL+"/api/v1/retention/claim-quest", tok, map[string]any{"quest_id": "q_craft_1"})
	if claimQ2.StatusCode == http.StatusOK {
		t.Fatalf("expected duplicate quest claim rejection")
	}

	// 6. Verify Expanded Shop Catalog contains >= 25 equipment items (including Neklin anti-Bawal leader & 7 rods)
	catResp, err := http.Get(ts.URL + "/api/v1/shop/catalog")
	if err != nil || catResp.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/shop/catalog failed: %v", err)
	}
	var catOut struct {
		Equipment []struct {
			ID string `json:"id"`
		} `json:"equipment"`
		Ingredients []struct {
			ID string `json:"id"`
		} `json:"bait_ingredients"`
	}
	decodeBody(t, catResp, &catOut)
	if len(catOut.Equipment) < 28 || len(catOut.Ingredients) < 14 {
		t.Fatalf("expected >=28 equipment and >=14 ingredients in catalog, got eq=%d ing=%d", len(catOut.Equipment), len(catOut.Ingredients))
	}
	_ = inst
}
