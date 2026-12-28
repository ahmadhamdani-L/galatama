package server_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"galatama/backend/internal/auth"
	"galatama/backend/internal/database"
	"galatama/backend/internal/economy"
	"galatama/backend/internal/inventory"
	"galatama/backend/internal/leaderboard"
	"galatama/backend/internal/matchmaking"
	gredis "galatama/backend/internal/redis"
	"galatama/backend/internal/room"
	"galatama/backend/internal/server"
	"galatama/backend/internal/shop"
	"galatama/backend/internal/tournament"

	"github.com/jackc/pgx/v5"
)

type auditSub string

func (p auditSub) PlayerID() string    { return string(p) }
func (p auditSub) SessionID() string   { return "audit-" + string(p) }
func (p auditSub) SendRaw([]byte) bool { return true }

type auditFaultStore struct{ database.Store }

func (s auditFaultStore) ApplyCurrencyMutation(context.Context, database.CurrencyMutation) (*database.CurrencyTransaction, *database.Currencies, error) {
	return nil, nil, context.DeadlineExceeded
}
func (s auditFaultStore) SaveBaitRecipe(context.Context, database.BaitRecipe) (*database.BaitRecipe, error) {
	return nil, context.DeadlineExceeded
}

type auditPaidOrder struct{}

func (auditPaidOrder) VerifyGooglePlayPurchase(context.Context, string, string) (string, error) {
	return "order-audit-1", nil
}

func auditFixture(t *testing.T, s database.Store) (*server.Instance, string, string) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	inst := server.NewInstance(server.Options{RootCtx: ctx, Store: s})
	t.Cleanup(func() {
		inst.Matchmaking.ShutdownAllRooms()
		cancel()
	})
	g, err := inst.Auth.RegisterOrRecoverGuest(context.Background(), "TestAngler", "", "")
	if err != nil {
		t.Fatalf("register guest: %v", err)
	}
	return inst, g.User.ID, g.AccessToken
}

func auditPost(inst *server.Instance, token, endpoint, body string) int {
	w := httptest.NewRecorder()
	r := httptest.NewRequest(http.MethodPost, "/api/v1/"+endpoint, strings.NewReader(body))
	r.Header.Set("Authorization", "Bearer "+token)
	inst.Handler.ServeHTTP(w, r)
	return w.Code
}

func auditDelete(inst *server.Instance, token, endpoint string) int {
	w := httptest.NewRecorder()
	r := httptest.NewRequest(http.MethodDelete, "/api/v1/"+endpoint, nil)
	r.Header.Set("Authorization", "Bearer "+token)
	inst.Handler.ServeHTTP(w, r)
	return w.Code
}

func auditBalance(t *testing.T, inst *server.Instance, u string) *database.Currencies {
	t.Helper()
	c, err := inst.Economy.GetBalances(context.Background(), u)
	if err != nil {
		t.Fatalf("balance: %v", err)
	}
	return c
}

func auditIngQty(t *testing.T, s database.Store, u string) int {
	t.Helper()
	a, err := s.ListPlayerInventory(context.Background(), u)
	if err != nil {
		t.Fatalf("list inventory: %v", err)
	}
	n := 0
	for _, b := range a {
		if b.ItemType == "bait_ingredient" {
			n += b.Quantity
		}
	}
	return n
}

func auditRecipe(n int) inventory.CraftParams {
	return inventory.CraftParams{
		RecipeName: "Test Mix",
		Ingredients: map[string]int{
			"ing_pelet_halus":     n,
			"ing_tepung_pengikat": 1,
			"ing_essen_lele":      1,
		},
		LiquidRatio: 0.5,
		KneadLevel:  0.55,
		BaitSize:    "medium",
		SaveRecipe:  true,
	}
}

func auditJoin(inst *server.Instance, rm *room.Room, u string) error {
	_, _, err := inst.Matchmaking.JoinPlayerToRoom(
		context.Background(), "direct", "pond_subang", room.TypeTournament, rm.ID(), "", "",
		room.JoinRequest{PlayerID: u, DisplayName: "Tester", Subscriber: auditSub(u)},
	)
	return err
}

func TestAudit_DailyFailureRetryable(t *testing.T) {
	ctx := context.Background()
	s := database.NewMemoryStore()
	inst, u, _ := auditFixture(t, s)
	b := auditBalance(t, inst, u)
	_, _, _, err := economy.NewRetentionService(auditFaultStore{s}).ClaimDailyCheckIn(ctx, u)
	if err == nil {
		t.Fatal("expected storage fault")
	}
	_, _, _, err = economy.NewRetentionService(s).ClaimDailyCheckIn(ctx, u)
	if err != nil {
		t.Fatalf("retry=%v, net gold=%d", err, auditBalance(t, inst, u).GoldBalance-b.GoldBalance)
	}
	if delta := auditBalance(t, inst, u).GoldBalance - b.GoldBalance; delta <= 0 {
		t.Fatalf("expected positive gold delta after retry, got %d", delta)
	}
}

func TestAudit_SeasonFailureRetryable(t *testing.T) {
	s := database.NewMemoryStore()
	inst, u, token := auditFixture(t, auditFaultStore{s})
	b := auditBalance(t, inst, u)
	first := auditPost(inst, token, "season-pass/claim", `{"tier":1}`)
	if first == http.StatusOK {
		t.Fatal("expected first call with failing store to fail")
	}
	inst.Store = s
	retry := auditPost(inst, token, "season-pass/claim", `{"tier":1}`)
	if retry != http.StatusOK {
		t.Fatalf("first=%d retry=%d net gold=%d", first, retry, auditBalance(t, inst, u).GoldBalance-b.GoldBalance)
	}
	if delta := auditBalance(t, inst, u).GoldBalance - b.GoldBalance; delta <= 0 {
		t.Fatalf("expected positive season gold delta after retry, got %d", delta)
	}
}

func TestAudit_RecipeFailureRollsBackIngredients(t *testing.T) {
	ctx := context.Background()
	s := database.NewMemoryStore()
	_, u, _ := auditFixture(t, s)
	before := auditIngQty(t, s, u)
	_, _, _, err := inventory.NewService(auditFaultStore{s}).CraftOplosanWithParams(ctx, u, auditRecipe(2))
	if err == nil {
		t.Fatal("expected recipe save fault")
	}
	if after := auditIngQty(t, s, u); after != before {
		t.Fatalf("error=%v ingredient delta=%d (expected 0)", err, after-before)
	}
}

func TestAudit_BadResponseToUnavailableGuest(t *testing.T) {
	ctx := context.Background()
	instA, uA, _ := auditFixture(t, nil)
	g, err := instA.Auth.RegisterOrRecoverGuest(ctx, "TestAngler", "", "")
	if err != nil {
		t.Fatal(err)
	}
	instB, _, _ := auditFixture(t, nil)
	h, err := instB.Auth.RegisterOrRecoverGuest(ctx, "TestAngler", g.GuestDeviceID, g.GuestSecret)
	if err == nil && h != nil && h.User.ID != g.User.ID && h.User.ID != uA {
		t.Fatalf("unknown recovery silently created a replacement account: %s", h.User.ID)
	}
	if err == nil {
		t.Fatal("expected ErrInvalidCredentials when recovering unknown guest device")
	}
}

func TestAudit_FullRoomDoesNotBurnTicket(t *testing.T) {
	ctx := context.Background()
	inst, _, _ := auditFixture(t, nil)
	rm, err := inst.Matchmaking.CreateRoom(ctx, matchmaking.CreateRoomSpec{
		PondID:          "pond_subang",
		RoomType:        room.TypeTournament,
		MaxPlayers:      2,
		DurationSeconds: 600,
	})
	if err != nil {
		t.Fatal(err)
	}
	for n := 0; n < 3; n++ {
		g, err := inst.Auth.RegisterOrRecoverGuest(ctx, fmt.Sprintf("Tester%d", n), "", "")
		if err != nil {
			t.Fatal(err)
		}
		u := g.User.ID
		b := auditBalance(t, inst, u).TicketBalance
		err = auditJoin(inst, rm, u)
		if n < 2 {
			if err != nil {
				t.Fatalf("join %d failed: %v", n, err)
			}
		} else if err == nil || auditBalance(t, inst, u).TicketBalance != b {
			t.Fatalf("admission=%v tickets %d -> %d", err, b, auditBalance(t, inst, u).TicketBalance)
		}
	}
}

func TestAudit_ConcurrentPurchaseRetrySingleGrant(t *testing.T) {
	ctx := context.Background()
	inst, u, _ := auditFixture(t, nil)
	n := auditIngQty(t, inst.Store, u)
	g := auditBalance(t, inst, u).GoldBalance
	results := make(chan error, 8)
	for j := 0; j < 8; j++ {
		go func() {
			_, _, err := inst.Shop.BuyBaitIngredient(ctx, u, "ing_pelet_halus", 1, "one-request-"+u)
			results <- err
		}()
	}
	for j := 0; j < 8; j++ {
		if err := <-results; err != nil {
			t.Fatalf("concurrent buy err: %v", err)
		}
	}
	if delta := auditIngQty(t, inst.Store, u) - n; delta != 1 {
		t.Fatalf("8 copies of same purchase returned %d items for %d gold", delta, g-auditBalance(t, inst, u).GoldBalance)
	}
}

func TestAudit_ExpiredTournamentClosesAndUnlists(t *testing.T) {
	ctx := context.Background()
	inst, _, _ := auditFixture(t, nil)
	rm, err := inst.Matchmaking.CreateRoom(ctx, matchmaking.CreateRoomSpec{
		PondID:          "pond_subang",
		RoomType:        room.TypeTournament,
		MaxPlayers:      2,
		DurationSeconds: 10,
	})
	if err != nil {
		t.Fatal(err)
	}
	time.Sleep(11500 * time.Millisecond)
	rooms := inst.Matchmaking.ListPublicRooms("pond_subang", room.TypeTournament)
	for _, r := range rooms {
		if r.RoomID == rm.ID() {
			t.Fatalf("expired room still listed: state=%s remaining=%d players=%d", r.State, r.RemainingSec, r.CurrentPlayers)
		}
	}
}

func TestAudit_RepeatedGooglePlayOrderIdempotent(t *testing.T) {
	ctx := context.Background()
	inst, u, _ := auditFixture(t, nil)
	m := shop.NewMonetizationService(inst.Store, auditPaidOrder{}, "")
	_, a, p, err := m.VerifyAndFulfillGooglePlay(ctx, u, "com.galatama.vip_monthly", "test-order")
	if err != nil {
		t.Fatal(err)
	}
	first := *p.VIPExpiresAt
	time.Sleep(25 * time.Millisecond)
	_, b, p2, err := m.VerifyAndFulfillGooglePlay(ctx, u, "com.galatama.vip_monthly", "test-order")
	if err != nil {
		t.Fatal(err)
	}
	if b.DiamondBalance != a.DiamondBalance || !p2.VIPExpiresAt.Equal(first) {
		t.Fatalf("same verified purchase changed VIP expiry by %v, diamond delta=%d", p2.VIPExpiresAt.Sub(first), b.DiamondBalance-a.DiamondBalance)
	}
}

func TestAudit_FinalizeRetryDoesNotDoubleCountWins(t *testing.T) {
	ctx := context.Background()
	inst, u, _ := auditFixture(t, nil)
	if err := inst.Store.CreateTournamentRecord(ctx, database.TournamentRecord{ID: "round1"}); err != nil {
		t.Fatal(err)
	}
	result := []database.TournamentResultRecord{{UserID: u, FinalRank: 1, TournamentID: "round1"}}
	for j := 0; j < 2; j++ {
		if err := inst.Store.FinalizeTournamentResults(ctx, "round1", result); err != nil {
			t.Fatal(err)
		}
	}
	p, _, err := inst.Store.GetProfileAndCurrencies(ctx, u)
	if err != nil {
		t.Fatal(err)
	}
	if p.TournamentsWon != 1 {
		t.Fatalf("expected 1 tournament win after retry, got %d", p.TournamentsWon)
	}
}

func TestAudit_BankTotalsAttributedPerStationBank(t *testing.T) {
	b := leaderboard.NewBoard(leaderboard.ModeTotalWeight)
	b.RecordCatchWithMeta("p", "Player", "", "ikan_mas", 4, 3, false, time.Now())
	b.RecordCatchWithMeta("p", "Player", "", "ikan_mas", 1, 40, false, time.Now())
	c := b.CategoriesSnapshot()
	if c.TotalWilayahA == nil || c.TotalWilayahB == nil || c.TotalWilayahA.TotalWeightKg != 4 || c.TotalWilayahB.TotalWeightKg != 1 {
		t.Fatalf("station 3 catch 4kg, station 40 catch 1kg, A=%+v B=%+v", c.TotalWilayahA, c.TotalWilayahB)
	}
}

func TestAudit_GoogleVerifierFailsClosedWhenAudienceRequired(t *testing.T) {
	v := &auth.HTTPTokenInfoVerifier{
		AllowedClientID: "",
		RequireAudience: true,
	}
	if _, err := v.VerifyIDToken(context.Background(), "fake-token"); err == nil {
		t.Fatal("expected HTTPTokenInfoVerifier with RequireAudience=true and empty AllowedClientID to fail closed")
	}
}

func TestAudit_StoreSuite(t *testing.T) {
	ctx := context.Background()
	var s database.Store = database.NewMemoryStore()
	var conn *pgx.Conn
	if url := os.Getenv("TEST_DATABASE_URL"); url != "" {
		if !strings.Contains(url, "@127.0.0.1:") && !strings.Contains(url, "@localhost:") {
			t.Fatal("use disposable local loopback database only")
		}
		pg, err := database.NewPostgresStore(ctx, url)
		if err != nil {
			t.Fatal(err)
		}
		s = pg
		conn, err = pgx.Connect(ctx, url)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() {
			_ = conn.Close(ctx)
			_ = pg.Close()
		})
	}
	inst, u, token := auditFixture(t, s)

	t.Run("IngredientRetry", func(t *testing.T) {
		before := auditBalance(t, inst, u).GoldBalance
		n := auditIngQty(t, s, u)
		for j := 0; j < 2; j++ {
			if _, _, err := inst.Shop.BuyBaitIngredient(ctx, u, "ing_pelet_halus", 1, "restock-"+u); err != nil {
				t.Fatal(err)
			}
		}
		if auditIngQty(t, s, u) != n+1 {
			t.Fatalf("one logical purchase, ingredient delta=%d gold delta=%d", auditIngQty(t, s, u)-n, auditBalance(t, inst, u).GoldBalance-before)
		}
	})

	t.Run("VIPDuration", func(t *testing.T) {
		if _, err := s.SetVIPStatus(ctx, u, 1, time.Now().Add(-time.Hour)); err != nil {
			t.Fatal(err)
		}
		if status := auditPost(inst, token, "season-pass/claim", `{"tier":1,"track":"vip"}`); status == http.StatusOK {
			t.Fatal("expired membership still gets VIP reward")
		}
		if _, _, err := s.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID: u, IdempotencyKey: "fund-" + u, Currency: database.CurrencyDiamond, Delta: 250, Reason: "test",
		}); err != nil {
			t.Fatal(err)
		}
		a, _, err := inst.Shop.BuyVIPPass(ctx, u, 30, "thirty-"+u)
		if err != nil {
			t.Fatal(err)
		}
		b, _, err := inst.Shop.BuyVIPPass(ctx, u, 7, "seven-"+u)
		if err != nil {
			t.Fatal(err)
		}
		if b.VIPExpiresAt.Before(*a.VIPExpiresAt) {
			t.Fatalf("7-day renewal reduced remaining time by %.1f days", a.VIPExpiresAt.Sub(*b.VIPExpiresAt).Hours()/24)
		}
	})

	t.Run("SeasonCatalog", func(t *testing.T) {
		b := auditBalance(t, inst, u).GoldBalance
		a := auditPost(inst, token, "season-pass/claim", `{"tier":1}`)
		c := auditPost(inst, token, "retention/claim-season-tier", `{"tier":1}`)
		if a == http.StatusOK && c == http.StatusOK {
			t.Fatalf("two independent tier-1 grants, gold delta=%d", auditBalance(t, inst, u).GoldBalance-b)
		}
	})

	t.Run("RecipeHistory", func(t *testing.T) {
		a, _, p, err := inst.Inventory.CraftOplosanWithParams(ctx, u, auditRecipe(2))
		if err != nil {
			t.Fatal(err)
		}
		b, _, _, err := inst.Inventory.CraftOplosanWithParams(ctx, u, auditRecipe(1))
		if err != nil {
			t.Fatal(err)
		}
		if b.ItemID == a.ItemID {
			t.Fatal("need distinct items")
		}
		after := inventory.NewService(s).LookupBaitProfileForPlayer(u, a.ItemID)
		if len(after.IngredientIDs) != len(p.IngredientIDs) {
			t.Fatalf("original ingredient count %d after cold reload %d", len(p.IngredientIDs), len(after.IngredientIDs))
		}
	})

	t.Run("History", func(t *testing.T) {
		a := database.FishingAttempt{UserID: u, EncounterID: "fish-" + u, PondID: "pond_subang", RodID: "rod_bamboo_starter", Outcome: "landed", StationNumber: 1}
		c := database.CatchRecord{EncounterID: a.EncounterID, UserID: u, PondID: a.PondID, SpeciesID: "ikan_mas", SpeciesName: "Ikan Mas", Rarity: "common", WeightKg: 2, LengthCm: 35, HookLocation: "mouth", IsValidCatch: true, GoldAwarded: 20, XPAwarded: 5, CaughtAt: time.Now()}
		if _, _, _, _, err := s.RecordLandedCatch(ctx, a, c, "reward-"+u); err != nil {
			t.Fatal(err)
		}
		h, err := s.ListRecentCatches(ctx, u, 2)
		if err != nil {
			t.Fatal(err)
		}
		if len(h) != 1 {
			t.Fatalf("got %d history rows", len(h))
		}
		if !h[0].IsValidCatch || h[0].HookLocation != "mouth" || h[0].SpeciesName == "" {
			t.Fatalf("valid=%v hook=%q species name=%q", h[0].IsValidCatch, h[0].HookLocation, h[0].SpeciesName)
		}
		for _, o := range []string{"foul_hooked", "rod_snapped", "bait_dissolved", "rejected_bait", "hook_slipped", "escaped"} {
			a.Outcome = o
			a.EncounterID = o + "-" + u
			if err := s.RecordFishingAttempt(ctx, a); err != nil {
				t.Fatalf("%s -> %v", o, err)
			}
		}
		// Verify HallOfFame SQL query runs cleanly without schema errors
		if _, err := s.ListPondBestCatches(ctx); err != nil {
			t.Fatalf("ListPondBestCatches failed: %v", err)
		}
	})

	t.Run("ClanExit", func(t *testing.T) {
		tag := strings.ToUpper(strings.ReplaceAll(u, "-", "")[:5])
		c, err := inst.Clan.Create(ctx, u, tag, "TestClan"+tag, "")
		if err != nil {
			t.Fatal(err)
		}
		if err := inst.Clan.Leave(ctx, u); err != nil {
			t.Fatal(err)
		}
		cs, err := inst.Clan.List(ctx)
		if err != nil {
			t.Fatal(err)
		}
		for _, v := range cs {
			if c.ID == v.ID {
				t.Fatalf("empty clan remains with count=%d", v.MemberCount)
			}
		}
	})

	if conn != nil {
		t.Run("TournamentEntryAndFinalizeIdempotency", func(t *testing.T) {
			rm, err := inst.Matchmaking.CreateRoom(ctx, matchmaking.CreateRoomSpec{
				PondID: "pond_subang", RoomType: room.TypeTournament, MaxPlayers: 50, DurationSeconds: 600, RankingMode: "heaviest_single",
			})
			if err != nil {
				t.Fatal(err)
			}
			b := auditBalance(t, inst, u).TicketBalance
			if err := auditJoin(inst, rm, u); err != nil {
				t.Fatal(err)
			}
			var n, m int
			if err := conn.QueryRow(ctx, "select count(distinct t.id),count(e.user_id) from tournaments t left join tournament_entries e on e.tournament_id=t.id where t.room_id=$1", rm.ID()).Scan(&n, &m); err != nil {
				t.Fatal(err)
			}
			if m != 1 {
				t.Fatalf("tournaments=%d entry rows=%d ticket delta=%d", n, m, auditBalance(t, inst, u).TicketBalance-b)
			}
			// Verify FinalizeTournamentResults retry is idempotent on live PostgreSQL too
			res := []database.TournamentResultRecord{{UserID: u, FinalRank: 1, TournamentID: rm.TournamentID()}}
			for j := 0; j < 2; j++ {
				if err := s.FinalizeTournamentResults(ctx, rm.TournamentID(), res); err != nil {
					t.Fatal(err)
				}
			}
			p, _, err := s.GetProfileAndCurrencies(ctx, u)
			if err != nil {
				t.Fatal(err)
			}
			if p.TournamentsWon != 1 {
				t.Fatalf("expected 1 PG tournament win after retry, got %d", p.TournamentsWon)
			}
		})
	}

	t.Run("AccountDeletion", func(t *testing.T) {
		gDel, err := inst.Auth.RegisterOrRecoverGuest(ctx, "DeleteMeAngler", "", "")
		if err != nil {
			t.Fatal(err)
		}
		delTag := strings.ToUpper(strings.ReplaceAll(gDel.User.ID, "-", "")[:5])
		if _, err := inst.Clan.Create(ctx, gDel.User.ID, delTag, "DelClan"+delTag, ""); err != nil {
			t.Fatal(err)
		}
		// Record a catch too so we verify ON DELETE RESTRICT FKs (clans + catch_records) delete cleanly!
		att := database.FishingAttempt{UserID: gDel.User.ID, EncounterID: "del-fish-" + gDel.User.ID, PondID: "pond_subang", RodID: "rod_bamboo_starter", Outcome: "landed", StationNumber: 2}
		cr := database.CatchRecord{EncounterID: att.EncounterID, UserID: gDel.User.ID, PondID: att.PondID, SpeciesID: "ikan_mas", SpeciesName: "Ikan Mas", Rarity: "common", WeightKg: 1.5, LengthCm: 30, HookLocation: "mouth", IsValidCatch: true, GoldAwarded: 10, XPAwarded: 5, CaughtAt: time.Now()}
		if _, _, _, _, err := s.RecordLandedCatch(ctx, att, cr, "del-rew-"+gDel.User.ID); err != nil {
			t.Fatal(err)
		}
		if code := auditDelete(inst, gDel.AccessToken, "profile/me"); code != http.StatusOK {
			t.Fatalf("DELETE /api/v1/profile/me returned %d", code)
		}
		if _, _, err := s.GetProfileAndCurrencies(ctx, gDel.User.ID); err == nil {
			t.Fatal("expected deleted account profile to be gone")
		}
	})

	t.Run("FriendAcceptRequiresPendingAndInviteAuth", func(t *testing.T) {
		gB, err := inst.Auth.RegisterOrRecoverGuest(ctx, "TargetFriend", "", "")
		if err != nil {
			t.Fatal(err)
		}
		// S06: Accepting without a pending friend request MUST fail
		if code := auditPost(inst, gB.AccessToken, "friends/accept", fmt.Sprintf(`{"requester_user_id":%q}`, u)); code == http.StatusOK {
			t.Fatal("expected accept without pending request to be rejected")
		}
		// S06: Inviting non-friend MUST fail
		if code := auditPost(inst, token, "friends/invite", fmt.Sprintf(`{"friend_user_id":%q}`, gB.User.ID)); code == http.StatusOK {
			t.Fatal("expected invite to non-friend to be rejected")
		}
		// Proper pending -> accept flow succeeds
		if code := auditPost(inst, token, "friends/request", fmt.Sprintf(`{"target_user_id":%q}`, gB.User.ID)); code != http.StatusOK {
			t.Fatalf("friend request failed: %d", code)
		}
		if code := auditPost(inst, gB.AccessToken, "friends/accept", fmt.Sprintf(`{"requester_user_id":%q}`, u)); code != http.StatusOK {
			t.Fatalf("valid friend accept failed: %d", code)
		}
		// S06: Inviting friend while NOT inside the room MUST fail
		if code := auditPost(inst, token, "friends/invite", fmt.Sprintf(`{"friend_user_id":%q,"room_id":"nonexistent"}`, gB.User.ID)); code != http.StatusForbidden {
			t.Fatalf("expected 403 inviting from unjoined room, got %d", code)
		}
	})

	t.Run("PublicProfilePrivacyBoundary", func(t *testing.T) {
		w := httptest.NewRecorder()
		r := httptest.NewRequest(http.MethodGet, "/api/v1/players/"+u, nil)
		inst.Handler.ServeHTTP(w, r)
		if w.Code != http.StatusOK {
			t.Fatalf("GET /api/v1/players/%s returned %d", u, w.Code)
		}
		var out struct {
			Profile map[string]any `json:"profile"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &out); err != nil {
			t.Fatal(err)
		}
		if _, leaked := out.Profile["vip_expires_at"]; leaked {
			t.Fatal("S05 violation: vip_expires_at leaked on public profile")
		}
		if _, leaked := out.Profile["equipped_bait_id"]; leaked {
			t.Fatal("S05 violation: equipped_bait_id leaked on public profile")
		}
	})

	t.Run("NoUnrenderedHatsInActiveCatalog", func(t *testing.T) {
		eqs, err := s.ListEquipmentCatalog(ctx)
		if err != nil {
			t.Fatal(err)
		}
		banned := map[string]bool{
			"hat_caping_sunda":  true,
			"hat_bucket_empang": true,
			"hat_kacamata_pro":  true,
			"hat_peci_jawara":   true,
		}
		for _, eq := range eqs {
			if banned[eq.ID] {
				t.Fatalf("B17 violation: unrendered hat %s is still active in catalog", eq.ID)
			}
		}
	})

	t.Run("DurableTournamentPayoutOutbox", func(t *testing.T) {
		outbox, ok := s.(database.TournamentPayoutOutbox)
		if !ok {
			t.Fatal("store must implement TournamentPayoutOutbox")
		}
		before := auditBalance(t, inst, u).GoldBalance
		key := "outbox_test_gold:" + u
		if err := outbox.EnqueueTournamentPayouts(ctx, []database.TournamentPayoutOutboxItem{{
			IdempotencyKey: key,
			TournamentID:   "tourn_outbox_1",
			UserID:         u,
			Currency:       database.CurrencyGold,
			Delta:          333,
		}}); err != nil {
			t.Fatal(err)
		}
		deliv, rem, err := outbox.DrainPendingTournamentPayouts(ctx, 50)
		if err != nil || deliv != 1 || rem != 0 {
			t.Fatalf("outbox drain failed: deliv=%d rem=%d err=%v", deliv, rem, err)
		}
		// Re-draining must be idempotent (0 additional gold)
		_, _, _ = outbox.DrainPendingTournamentPayouts(ctx, 50)
		if got := auditBalance(t, inst, u).GoldBalance - before; got != 333 {
			t.Fatalf("expected +333 gold from outbox, got +%d", got)
		}
	})

	t.Run("ScheduledEventServerValidation", func(t *testing.T) {
		// Unknown event_id must return 404
		if code := auditPost(inst, token, "matchmaking/tournament-queue", `{"event_id":"nonexistent_event"}`); code != http.StatusNotFound {
			t.Fatalf("expected 404 for unknown event_id, got %d", code)
		}
		// Any inactive scheduled event must return 409 Conflict
		sched := tournament.BuildDailySchedule(time.Now())
		for _, ev := range sched.Schedule {
			if !ev.IsActive {
				if code := auditPost(inst, token, "matchmaking/tournament-queue", fmt.Sprintf(`{"event_id":%q}`, ev.EventID)); code != http.StatusConflict {
					t.Fatalf("expected 409 for inactive event %s, got %d", ev.EventID, code)
				}
				break
			}
		}
	})

	if redisURL := os.Getenv("TEST_REDIS_URL"); redisURL != "" {
		t.Run("LiveRedisCoordinator", func(t *testing.T) {
			rc, err := gredis.NewRedisCoordinator(ctx, redisURL)
			if err != nil {
				t.Fatalf("redis connect: %v", err)
			}
			defer func() { _ = rc.Close() }()
			if err := rc.Ping(ctx); err != nil {
				t.Fatalf("redis ping: %v", err)
			}
			if err := rc.SetPlayerPresence(ctx, u, "rm_audit_redis", 30*time.Second); err != nil {
				t.Fatalf("redis set presence: %v", err)
			}
			got, err := rc.GetPlayerPresence(ctx, u)
			if err != nil || got != "rm_audit_redis" {
				t.Fatalf("redis presence mismatch: got=%q err=%v", got, err)
			}
			ok1, err := rc.AllowRateLimit(ctx, "audit_rl_"+u, 2, 10*time.Second)
			ok2, _ := rc.AllowRateLimit(ctx, "audit_rl_"+u, 2, 10*time.Second)
			ok3, _ := rc.AllowRateLimit(ctx, "audit_rl_"+u, 2, 10*time.Second)
			if err != nil || !ok1 || !ok2 || ok3 {
				t.Fatalf("redis fixed-window rate limit failed: ok1=%v ok2=%v ok3=%v err=%v", ok1, ok2, ok3, err)
			}
		})
	}
}
