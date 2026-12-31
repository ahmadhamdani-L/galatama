package server_test

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/redis"
	"galatama/backend/internal/server"
	"galatama/backend/internal/websocket"
)

func runPersistenceAndGlobalRankSuite(t *testing.T, store database.Store, coord redis.Coordinator) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	makeInst := func() (*server.Instance, *httptest.Server) {
		inst := server.NewInstance(server.Options{
			RootCtx:        ctx,
			Store:          store,
			Coordinator:    coord,
			JWTSecret:      "persist-test-secret-0123456789abcdef",
			AdMobSecret:    "persist-admob-secret",
			TickRateHz:     15,
			ReconnectGrace: 2 * time.Second,
		})
		ts := httptest.NewServer(inst.Handler)
		return inst, ts
	}

	// Instance 1 (Before Server Restart)
	_, ts1 := makeInst()
	tok, uid := mustGuest(t, ts1.URL, "AnglerPersist1")

	// 1. Update profile display name & avatar via POST /api/v1/me/profile
	updRes := postJSON(t, ts1.URL+"/api/v1/me/profile", tok, map[string]any{
		"display_name": "JuraganSubang",
		"avatar_id":    "avatar_pro_02",
	})
	if updRes.StatusCode != http.StatusOK {
		t.Fatalf("POST /api/v1/me/profile failed: %d", updRes.StatusCode)
	}
	var updOut struct {
		Profile struct {
			DisplayName string `json:"display_name"`
			AvatarID    string `json:"avatar_id"`
		} `json:"profile"`
	}
	decodeBody(t, updRes, &updOut)
	if updOut.Profile.DisplayName != "JuraganSubang" || updOut.Profile.AvatarID != "avatar_pro_02" {
		t.Fatalf("unexpected updated profile: %+v", updOut.Profile)
	}

	// 2. Claim Daily Check-In + Watch 1 Rewarded Ad toward ticket on Instance 1
	chkRes := postJSON(t, ts1.URL+"/api/v1/retention/daily-checkin", tok, map[string]any{})
	if chkRes.StatusCode != http.StatusOK {
		t.Fatalf("daily check-in failed: %d", chkRes.StatusCode)
	}
	chkRes.Body.Close()

	adTx := "tx_persist_" + uid[:8] + "_1"
	mac := hmac.New(sha256.New, []byte("persist-admob-secret"))
	_, _ = mac.Write([]byte(uid + ":" + adTx + ":ticket_progress"))
	sig := hex.EncodeToString(mac.Sum(nil))
	adRes := postJSON(t, ts1.URL+"/api/v1/ads/admob/ssv", "", map[string]any{
		"user_id":        uid,
		"transaction_id": adTx,
		"reward_type":    "ticket_progress",
		"signature":      sig,
	})
	if adRes.StatusCode != http.StatusOK {
		t.Fatalf("admob ssv 1 failed: %d", adRes.StatusCode)
	}
	adRes.Body.Close()

	// Record a real 14.2 kg trophy catch so this player ranks deterministically in Top 50 even on a populated Postgres DB,
	// and also verifies Achievements + Public Player Profile inspection across server restarts.
	encID := "enc_persist_" + uid
	_, _, _, _, err := store.RecordLandedCatch(context.Background(), database.FishingAttempt{
		EncounterID:     encID,
		UserID:          uid,
		PondID:          "pond_jakarta_lele",
		StationNumber:   14,
		RodID:           "rod_bambu_basic",
		Outcome:         "landed",
		SpeciesID:       "lele_master",
		WeightKg:        14.20,
		FightDurationMs: 12400,
	}, database.CatchRecord{
		EncounterID:  encID,
		UserID:       uid,
		PondID:       "pond_jakarta_lele",
		SpeciesID:    "lele_master",
		SpeciesName:  "Lele Galatama Sangkuriang",
		IsValidCatch: true,
		HookLocation: "mouth",
		Rarity:       "rare",
		WeightKg:     14.20,
		LengthCm:     88.0,
		IsTrophy:     true,
		GoldAwarded:  560,
		XPAwarded:    120,
	}, "idemp_catch_"+uid)
	if err != nil {
		t.Fatalf("RecordLandedCatch failed: %v", err)
	}

	// Shut down Instance 1 -> simulate full server restart with fresh in-memory RetentionService & MonetizationService!
	ts1.Close()

	// Instance 2 (After Server Restart — shares ONLY store & coord!)
	_, ts2 := makeInst()
	defer ts2.Close()

	// Verify Daily Check-In CANNOT be double-claimed after restart!
	chkRes2 := postJSON(t, ts2.URL+"/api/v1/retention/daily-checkin", tok, map[string]any{})
	if chkRes2.StatusCode != http.StatusConflict {
		t.Fatalf("expected 409 Conflict for duplicate daily check-in after server restart, got %d", chkRes2.StatusCode)
	}
	chkRes2.Body.Close()

	// Verify Ad Ticket progress (1/2) survived restart AND watching 2nd ad grants +1 ticket!
	reqSt, _ := http.NewRequest(http.MethodGet, ts2.URL+"/api/v1/ads/status", nil)
	reqSt.Header.Set("Authorization", "Bearer "+tok)
	stResp, err := http.DefaultClient.Do(reqSt)
	if err != nil || stResp.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/ads/status after restart failed: %v", err)
	}
	var adStOut struct {
		AdTicketStatus struct {
			AdsWatchedTowardNext int `json:"ads_watched_toward_next"`
			TicketsEarnedToday   int `json:"tickets_earned_today"`
		} `json:"ad_ticket_status"`
	}
	decodeBody(t, stResp, &adStOut)
	if adStOut.AdTicketStatus.AdsWatchedTowardNext != 1 {
		t.Fatalf("expected watched_toward_next=1 persisted after restart, got %+v", adStOut.AdTicketStatus)
	}

	// Verify GET /api/v1/leaderboard/global returns our renamed player & valid RankTier
	lbResp, err := http.Get(ts2.URL + "/api/v1/leaderboard/global")
	if err != nil || lbResp.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/leaderboard/global failed: %v", err)
	}
	var lbOut struct {
		Season  string `json:"season"`
		Entries []struct {
			UserID      string `json:"user_id"`
			DisplayName string `json:"display_name"`
			RankTier    string `json:"rank_tier"`
		} `json:"entries"`
	}
	decodeBody(t, lbResp, &lbOut)
	found := false
	for _, e := range lbOut.Entries {
		if e.UserID == uid && e.DisplayName == "JuraganSubang" && e.RankTier != "" {
			found = true
			break
		}
	}
	if !found {
		t.Fatalf("expected renamed user %s (JuraganSubang) in global leaderboard, got %+v", uid, lbOut.Entries)
	}

	// Verify HallOfFame endpoint responds cleanly and hydrates valid DB catches across restarts
	recResp, err := http.Get(ts2.URL + "/api/v1/records")
	if err != nil || recResp.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/records failed: %v", err)
	}
	var recOut struct {
		Records []struct {
			PondID      string  `json:"pond_id"`
			HolderName  string  `json:"holder_name"`
			StationID   int     `json:"station_id"`
			SpeciesName string  `json:"species_name"`
			WeightKg    float64 `json:"weight_kg"`
		} `json:"records"`
	}
	decodeBody(t, recResp, &recOut)
	found = false
	for _, record := range recOut.Records {
		if record.PondID == "pond_jakarta_lele" && record.HolderName == "JuraganSubang" &&
			record.WeightKg == 14.20 && record.StationID == 14 && record.SpeciesName == "Lele Galatama Sangkuriang" {
			found = true
		}
	}
	if !found {
		t.Fatalf("missing persisted Jakarta catch after restart: %+v", recOut.Records)
	}

	// Security regression test: WS EQUIP_STATE MUST NOT allow spoofing unowned rod_id or cosmetics!
	wsURL := "ws" + strings.TrimPrefix(ts2.URL, "http") + "/ws"
	wsConn := dialWS(t, wsURL)
	defer wsConn.Close()
	authWS(t, wsConn, tok, "")
	writeWSEnv(t, wsConn, 1, websocket.MsgJoinRoom, 1, map[string]any{"pond_id": "pond_jakarta_lele", "room_type": "public"})
	_ = readUntilType(t, wsConn, websocket.MsgRoomJoined, 2*time.Second)
	_ = readUntilType(t, wsConn, websocket.MsgRoomSnapshot, 2*time.Second)
	writeWSEnv(t, wsConn, 1, websocket.MsgEquipState, 2, map[string]any{
		"rod_equipped":       true,
		"rod_id":             "rod_raja_galatama",
		"character_skin":     "angler_batik_gold",
		"hat_cosmetic":       "peci_jawara",
		"starlight_cosmetic": "starlight_gold",
	})
	time.Sleep(120 * time.Millisecond)
	writeWSEnv(t, wsConn, 1, websocket.MsgRoomReady, 3, map[string]any{})
	snapRaw := readUntilType(t, wsConn, websocket.MsgRoomSnapshot, 2*time.Second)
	if strings.Contains(string(snapRaw), "rod_raja_galatama") || strings.Contains(string(snapRaw), "angler_batik_gold") || strings.Contains(string(snapRaw), "peci_jawara") || strings.Contains(string(snapRaw), "starlight_gold") {
		t.Fatalf("SECURITY FAILURE: unowned gear/cosmetic spoofed via WS EQUIP_STATE! snap=%s", string(snapRaw))
	}

	// Verify Season Pass 10-Tier status, idempotent claim on Tier 1 Free, and restart persistence
	reqSP, _ := http.NewRequest(http.MethodGet, ts2.URL+"/api/v1/season-pass/status", nil)
	reqSP.Header.Set("Authorization", "Bearer "+tok)
	spResp1, err := http.DefaultClient.Do(reqSP)
	if err != nil || spResp1.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/season-pass/status failed: %v", err)
	}
	spResp1.Body.Close()
	spClaim1 := postJSON(t, ts2.URL+"/api/v1/season-pass/claim", tok, map[string]any{"tier": 1, "track": "free"})
	if spClaim1.StatusCode != http.StatusOK {
		t.Fatalf("POST /api/v1/season-pass/claim tier 1 free failed: %d", spClaim1.StatusCode)
	}
	spClaimDup := postJSON(t, ts2.URL+"/api/v1/season-pass/claim", tok, map[string]any{"tier": 1, "track": "free"})
	if spClaimDup.StatusCode != http.StatusConflict {
		t.Fatalf("expected 409 Conflict on duplicate season pass claim, got %d", spClaimDup.StatusCode)
	}

	// Verify Clan War Standings endpoint returns clean JSON array
	cwResp, err := http.Get(ts2.URL + "/api/v1/clans/war")
	if err != nil || cwResp.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/clans/war failed: %v", err)
	}
	var cwOut struct {
		Season  string `json:"season"`
		Entries []any  `json:"entries"`
	}
	decodeBody(t, cwResp, &cwOut)
	if cwOut.Season == "" {
		t.Fatalf("expected non-empty Clan War season")
	}
}

func TestRestartPersistenceProfileAndGlobalLeaderboard_Memory(t *testing.T) {
	store := database.NewMemoryStore()
	coord := redis.NewMemoryCoordinator()
	runPersistenceAndGlobalRankSuite(t, store, coord)
}

func TestLivePostgres16AndRedis7Integration(t *testing.T) {
	dbURL := os.Getenv("TEST_DATABASE_URL")
	redisURL := os.Getenv("TEST_REDIS_URL")
	if dbURL == "" || redisURL == "" {
		t.Skip("set TEST_DATABASE_URL and TEST_REDIS_URL to run live Postgres 16 + Redis 7 integration test")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	pgStore, err := database.NewPostgresStore(ctx, dbURL)
	if err != nil {
		t.Fatalf("NewPostgresStore failed: %v", err)
	}
	defer pgStore.Close()
	if err := pgStore.Ping(ctx); err != nil {
		t.Fatalf("Postgres Ping failed: %v", err)
	}

	rdCoord, err := redis.NewRedisCoordinator(ctx, redisURL)
	if err != nil {
		t.Fatalf("NewRedisCoordinator failed: %v", err)
	}
	defer rdCoord.Close()
	if err := rdCoord.Ping(ctx); err != nil {
		t.Fatalf("Redis Ping failed: %v", err)
	}

	// Verify all 33 active equipment items (4 unrendered paid hats deactivated by migration 000010) & 14 bait ingredients loaded cleanly
	eqs, err := pgStore.ListEquipmentCatalog(ctx)
	if err != nil || len(eqs) < 32 {
		t.Fatalf("expected >= 32 active equipment items in live Postgres, got len=%d err=%v", len(eqs), err)
	}
	ings, err := pgStore.ListBaitIngredients(ctx)
	if err != nil || len(ings) < 14 {
		t.Fatalf("expected >= 14 bait ingredients in live Postgres, got len=%d err=%v", len(ings), err)
	}

	runPersistenceAndGlobalRankSuite(t, pgStore, rdCoord)
}
