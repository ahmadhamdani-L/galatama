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

func TestAllFiveHighECPMRewardedPlacementsAndVIPStatus(t *testing.T) {
	inst, ts, _ := newFullGameplayTestServer(t)
	tok, uid := mustGuest(t, ts.URL, "SultanIklan")

	// 1. double_catch_gold with catch_id anti-double-dip + idempotent tx replay
	rt1 := "double_catch_gold:catch_babon_77"
	r1 := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": "tx_2x_catch_1",
		"reward_type":    rt1,
		"signature":      signAdMobTest("test-admob-secret", uid, "tx_2x_catch_1", rt1),
	})
	if r1.StatusCode != http.StatusOK {
		t.Fatalf("double_catch_gold failed: %d", r1.StatusCode)
	}
	var out1 struct {
		Currencies struct {
			GoldBalance int64 `json:"gold_balance"`
		} `json:"currencies"`
		AdStatus struct {
			DoubleCatchUsed int  `json:"double_catch_used_today"`
			DoubleCatchCap  int  `json:"double_catch_cap"`
			VIPAdFree       bool `json:"vip_ad_free"`
		} `json:"ad_ticket_status"`
	}
	decodeBody(t, r1, &out1)
	if out1.Currencies.GoldBalance != 600 || out1.AdStatus.DoubleCatchUsed != 1 || out1.AdStatus.DoubleCatchCap != 6 || out1.AdStatus.VIPAdFree {
		t.Fatalf("unexpected double_catch_gold result: %+v", out1)
	}
	// Same tx replay is idempotent (still 600 Gold)
	r1Rep := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": "tx_2x_catch_1",
		"reward_type":    rt1,
		"signature":      signAdMobTest("test-admob-secret", uid, "tx_2x_catch_1", rt1),
	})
	if r1Rep.StatusCode != http.StatusOK {
		t.Fatalf("double_catch_gold replay failed: %d", r1Rep.StatusCode)
	}
	decodeBody(t, r1Rep, &out1)
	if out1.Currencies.GoldBalance != 600 {
		t.Fatalf("replay must not double-grant gold, got %d", out1.Currencies.GoldBalance)
	}
	// Different tx trying to double the SAME catch_babon_77 must be rejected with HTTP 409!
	r1DupCatch := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": "tx_2x_catch_1_cheat",
		"reward_type":    rt1,
		"signature":      signAdMobTest("test-admob-secret", uid, "tx_2x_catch_1_cheat", rt1),
	})
	if r1DupCatch.StatusCode != http.StatusConflict {
		t.Fatalf("expected HTTP 409 for doubling same catch twice, got %d", r1DupCatch.StatusCode)
	}
	r1DupCatch.Body.Close()

	// 2. free_rod_repair: damage starter rod to 10/100, then verify Rewarded Ad restores it to 100/100!
	if _, err := inst.Store.AdjustEquipmentDurability(t.Context(), uid, "rod_bamboo_starter", -90); err != nil {
		t.Fatalf("damage rod: %v", err)
	}
	rtRep := "free_rod_repair:rod_bamboo_starter"
	rRep := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": "tx_free_rep_1",
		"reward_type":    rtRep,
		"signature":      signAdMobTest("test-admob-secret", uid, "tx_free_rep_1", rtRep),
	})
	if rRep.StatusCode != http.StatusOK {
		t.Fatalf("free_rod_repair failed: %d", rRep.StatusCode)
	}
	rRep.Body.Close()
	owned, err := inst.Store.ListOwnedEquipment(t.Context(), uid)
	if err != nil {
		t.Fatalf("list owned equipment: %v", err)
	}
	repairedOK := false
	for _, o := range owned {
		if o.EquipmentID == "rod_bamboo_starter" && o.DurabilityCurrent == 100 {
			repairedOK = true
		}
	}
	if !repairedOK {
		t.Fatalf("expected rod_bamboo_starter durability restored to 100, got %+v", owned)
	}

	// 3. double_daily_reward -> +150 Gold (600 -> 750)
	rtDaily := "double_daily_reward"
	rDaily := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": "tx_daily_2x_1",
		"reward_type":    rtDaily,
		"signature":      signAdMobTest("test-admob-secret", uid, "tx_daily_2x_1", rtDaily),
	})
	if rDaily.StatusCode != http.StatusOK {
		t.Fatalf("double_daily_reward failed: %d", rDaily.StatusCode)
	}
	var outDaily struct {
		Currencies struct {
			GoldBalance int64 `json:"gold_balance"`
		} `json:"currencies"`
	}
	decodeBody(t, rDaily, &outDaily)
	if outDaily.Currencies.GoldBalance != 750 {
		t.Fatalf("expected 750 gold after double_daily_reward, got %d", outDaily.Currencies.GoldBalance)
	}

	// 4. emergency_bait_pack -> +2 pelet, +1 tepung, +1 essen lele; cap 3/day enforced on 4th
	beforeInv, _ := inst.Store.ListPlayerInventory(t.Context(), uid)
	beforePelet := 0
	for _, st := range beforeInv {
		if st.ItemType == "bait_ingredient" && st.ItemID == "ing_pelet_halus" {
			beforePelet = st.Quantity
		}
	}
	for i := 1; i <= 3; i++ {
		tx := fmt.Sprintf("tx_emerg_bait_%d", i)
		rb := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
			"user_id":        uid,
			"transaction_id": tx,
			"reward_type":    "emergency_bait_pack",
			"signature":      signAdMobTest("test-admob-secret", uid, tx, "emergency_bait_pack"),
		})
		if rb.StatusCode != http.StatusOK {
			t.Fatalf("emergency_bait_pack #%d failed: %d", i, rb.StatusCode)
		}
		rb.Body.Close()
	}
	// Replay of tx #1 must NOT grant extra ingredients or hit 429!
	rbRep := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": "tx_emerg_bait_1",
		"reward_type":    "emergency_bait_pack",
		"signature":      signAdMobTest("test-admob-secret", uid, "tx_emerg_bait_1", "emergency_bait_pack"),
	})
	if rbRep.StatusCode != http.StatusOK {
		t.Fatalf("emergency_bait_pack replay failed: %d", rbRep.StatusCode)
	}
	rbRep.Body.Close()

	// 4th distinct tx must hit daily cap HTTP 429!
	rbCap := postJSON(t, ts.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": "tx_emerg_bait_4_cap",
		"reward_type":    "emergency_bait_pack",
		"signature":      signAdMobTest("test-admob-secret", uid, "tx_emerg_bait_4_cap", "emergency_bait_pack"),
	})
	if rbCap.StatusCode != http.StatusTooManyRequests {
		t.Fatalf("expected HTTP 429 on 4th emergency_bait_pack, got %d", rbCap.StatusCode)
	}
	rbCap.Body.Close()

	afterInv, _ := inst.Store.ListPlayerInventory(t.Context(), uid)
	afterPelet := 0
	for _, st := range afterInv {
		if st.ItemType == "bait_ingredient" && st.ItemID == "ing_pelet_halus" {
			afterPelet = st.Quantity
		}
	}
	if afterPelet != beforePelet+6 { // 3 packs * 2 pelet = +6
		t.Fatalf("expected +6 ing_pelet_halus after 3 packs (and 1 replay), before=%d after=%d", beforePelet, afterPelet)
	}

	// 5. Verify /api/v1/ads/status returns all new quota counters
	reqSt, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/v1/ads/status", nil)
	reqSt.Header.Set("Authorization", "Bearer "+tok)
	resSt, err := http.DefaultClient.Do(reqSt)
	if err != nil || resSt.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/ads/status failed: %v", err)
	}
	var stOut struct {
		AdStatus struct {
			DoubleCatchUsed   int `json:"double_catch_used_today"`
			FreeRepairUsed    int `json:"free_repair_used_today"`
			DoubleDailyUsed   int `json:"double_daily_used_today"`
			EmergencyBaitUsed int `json:"emergency_bait_used_today"`
		} `json:"ad_ticket_status"`
	}
	decodeBody(t, resSt, &stOut)
	if stOut.AdStatus.DoubleCatchUsed != 1 || stOut.AdStatus.FreeRepairUsed != 1 || stOut.AdStatus.DoubleDailyUsed != 1 || stOut.AdStatus.EmergencyBaitUsed != 3 {
		t.Fatalf("unexpected /api/v1/ads/status counters: %+v", stOut.AdStatus)
	}
}
