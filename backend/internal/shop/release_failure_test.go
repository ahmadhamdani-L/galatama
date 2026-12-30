package shop_test

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"net/url"
	"os"
	"testing"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/shop"
)

// Use only disposable data. Choose the same loopback PostgreSQL service as CI.
type verifiedOrder struct{}

func (verifiedOrder) VerifyGooglePlayPurchase(_ context.Context, _ string, token string) (string, error) {
	return "fixture-order-" + token, nil
}

type retryStore struct {
	database.Store
	failVIP  bool
	failSave bool
}

func (s *retryStore) SetVIPStatus(ctx context.Context, user string, tier int, until time.Time) (*database.PlayerProfile, error) {
	if s.failVIP {
		s.failVIP = false
		return nil, errors.New("fixture: write interrupted")
	}
	return s.Store.SetVIPStatus(ctx, user, tier, until)
}

func (s *retryStore) RecordVerifiedPurchase(ctx context.Context, p database.PurchaseRecord, g *database.CurrencyMutation) (*database.PurchaseRecord, *database.Currencies, error) {
	if s.failSave {
		s.failSave = false
		return nil, nil, errors.New("fixture: write interrupted")
	}
	return s.Store.RecordVerifiedPurchase(ctx, p, g)
}

func newFixture(t *testing.T) (*retryStore, string) {
	t.Helper()
	ctx := context.Background()
	var base database.Store = database.NewMemoryStore()
	if raw := os.Getenv("TEST_DATABASE_URL"); raw != "" {
		target, err := url.Parse(raw)
		if err != nil || (target.Hostname() != "127.0.0.1" && target.Hostname() != "localhost" && target.Hostname() != "::1") {
			t.Skip("requires disposable loopback database")
		}
		pg, err := database.NewPostgresStore(ctx, raw)
		if err != nil {
			t.Fatal(err)
		}
		base = pg
	}
	t.Cleanup(func() { _ = base.Close() })
	s := &retryStore{Store: base}
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		t.Fatal(err)
	}
	uid := fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:])
	u, _, _, err := s.CreateGuestUser(ctx, uid, "guest_"+uid, "test", "Fixture", "ref")
	if err != nil {
		t.Fatal(err)
	}
	return s, u.ID
}

// Verification succeeds twice for the same order. Only the first VIP write fails.
func TestReadinessVIPRetry(t *testing.T) {
	ctx := context.Background()
	s, id := newFixture(t)
	s.failVIP = true
	svc := shop.NewMonetizationService(s, verifiedOrder{}, "")
	_, _, _, err := svc.VerifyAndFulfillGooglePlay(ctx, id, "com.galatama.vip_monthly", id)
	if err == nil || s.failVIP {
		t.Fatal("expected first attempt failure")
	}
	order, balance, profile, err := svc.VerifyAndFulfillGooglePlay(ctx, id, "com.galatama.vip_monthly", id)
	if err != nil {
		t.Fatal(err)
	}
	t.Logf("retry status=%s replay=%v VIP tier=%d expiry=%v diamonds=%d", order.Status, order.IdempotentReplay, profile.VIPTier, profile.VIPExpiresAt, balance.DiamondBalance)
	if profile.VIPTier == 0 || profile.VIPExpiresAt == nil || !profile.VIPExpiresAt.After(time.Now()) || balance.DiamondBalance != 100 {
		t.Error("expected one active VIP membership and one diamond grant after retry")
	}
}

func testDailyAd(svc *shop.MonetizationService, id string) (*database.PurchaseRecord, error) {
	tx := "fixture-" + id
	tag := hmac.New(sha256.New, []byte("fixture"))
	tag.Write([]byte(id + ":" + tx + ":double_daily_reward"))
	p, _, err := svc.VerifyAndFulfillAdMobSSV(context.Background(), id, tx, "double_daily_reward", hex.EncodeToString(tag.Sum(nil)))
	return p, err
}

// The first storage attempt fails before any purchase or currency mutation.
func TestReadinessAdRetry(t *testing.T) {
	s, id := newFixture(t)
	s.failSave = true
	svc := shop.NewMonetizationService(s, nil, "fixture")
	_, before, err := s.GetProfileAndCurrencies(context.Background(), id)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := testDailyAd(svc, id); err == nil || s.failSave {
		t.Fatal("expected first attempt failure")
	}
	p, err := testDailyAd(svc, id)
	if err != nil {
		t.Fatal(err)
	}
	_, after, err := s.GetProfileAndCurrencies(context.Background(), id)
	if err != nil {
		t.Fatal(err)
	}
	saved, err := s.HasPurchaseOrder(context.Background(), "admob:fixture-"+id)
	t.Logf("retry replay=%v saved=%v delta gold=%d err=%v", p.IdempotentReplay, saved, after.GoldBalance-before.GoldBalance, err)
	if err != nil || !saved || after.GoldBalance-before.GoldBalance != 150 {
		t.Error("retry did not restore grant")
	}
}

// The store survives a restart of the monetization service.
func TestReadinessAdCounterRestart(t *testing.T) {
	s, id := newFixture(t)
	svc := shop.NewMonetizationService(s, nil, "fixture")
	if _, err := testDailyAd(svc, id); err != nil {
		t.Fatal(err)
	}
	before := svc.GetAdTicketStatus(id)
	after := shop.NewMonetizationService(s, nil, "fixture").GetAdTicketStatus(id)
	t.Logf("same store before=%d after new service=%d", before.DoubleDailyUsedToday, after.DoubleDailyUsedToday)
	if before.DoubleDailyUsedToday != 1 || before.DoubleDailyUsedToday != after.DoubleDailyUsedToday {
		t.Error("lost daily counter across restart")
	}
}

// Multiple callbacks can arrive on different instances, including repeats after a timeout.
func TestReadinessAdParallelCallbacks(t *testing.T) {
	s, id := newFixture(t)
	_, before, err := s.GetProfileAndCurrencies(t.Context(), id)
	if err != nil {
		t.Fatal(err)
	}
	results := make(chan error, 16)
	for i := 0; i < cap(results); i++ {
		go func(n int) {
			svc := shop.NewMonetizationService(s, nil, "fixture")
			tx := fmt.Sprintf("ad-%s-%d", id, n%8)
			tag := hmac.New(sha256.New, []byte("fixture"))
			tag.Write([]byte(id + ":" + tx + ":double_daily_reward"))
			_, _, err := svc.VerifyAndFulfillAdMobSSV(t.Context(), id, tx, "double_daily_reward", hex.EncodeToString(tag.Sum(nil)))
			results <- err
		}(i)
	}
	successes := 0
	for i := 0; i < cap(results); i++ {
		if err := <-results; err == nil {
			successes++
		} else if !errors.Is(err, shop.ErrAdDailyCapReached) {
			t.Error(err)
		}
	}
	_, after, err := s.GetProfileAndCurrencies(t.Context(), id)
	if err != nil {
		t.Fatal(err)
	}
	state := shop.NewMonetizationService(s, nil, "fixture").GetAdTicketStatus(id)
	if successes != 2*shop.DailyMaxDoubleDaily || state.DoubleDailyUsedToday != shop.DailyMaxDoubleDaily || after.GoldBalance-before.GoldBalance != 150*shop.DailyMaxDoubleDaily {
		t.Fatalf("unexpected successes=%d, usage=%d, gold=%d", successes, state.DoubleDailyUsedToday, after.GoldBalance-before.GoldBalance)
	}
}

func TestReadinessInventoryRollback(t *testing.T) {
	s, id := newFixture(t)
	ctx := t.Context()
	svc := shop.NewMonetizationService(s, nil, "fixture")
	const rod = "rod_bamboo_starter"
	damaged, err := s.AdjustEquipmentDurability(ctx, id, rod, -20)
	if err != nil {
		t.Fatal(err)
	}
	durability := func() int {
		items, err := s.ListOwnedEquipment(ctx, id)
		if err != nil {
			t.Fatal(err)
		}
		for _, item := range items {
			if item.EquipmentID == rod {
				return item.DurabilityCurrent
			}
		}
		t.Fatal("missing starter rod")
		return 0
	}
	quantity := func() int {
		items, err := s.ListPlayerInventory(ctx, id)
		if err != nil {
			t.Fatal(err)
		}
		total := 0
		for _, item := range items {
			total += item.Quantity
		}
		return total
	}
	for _, test := range []struct {
		placement string
		read      func() int
		delta     int
	}{
		{"free_rod_repair:" + rod, durability, 20},
		{"emergency_bait_pack", quantity, 4},
	} {
		before := test.read()
		if test.delta == 20 && before != damaged.DurabilityCurrent {
			t.Fatal("durability mismatch")
		}
		tx := fmt.Sprintf("inv-%d-%s", test.delta, id)
		claim := func() error {
			tag := hmac.New(sha256.New, []byte("fixture"))
			tag.Write([]byte(id + ":" + tx + ":" + test.placement))
			_, _, err := svc.VerifyAndFulfillAdMobSSV(ctx, id, tx, test.placement, hex.EncodeToString(tag.Sum(nil)))
			return err
		}
		s.failSave = true
		if err := claim(); err == nil || s.failSave || test.read() != before {
			t.Fatalf("%s did not roll back after a failed order: %v", test.placement, err)
		}
		for i := 0; i < 2; i++ {
			if err := claim(); err != nil {
				t.Fatal(err)
			}
		}
		if delta := test.read() - before; delta != test.delta {
			t.Fatalf("%s got change %d, want %d", test.placement, delta, test.delta)
		}
	}
}

func TestReadinessStarterPackReplay(t *testing.T) {
	s, id := newFixture(t)
	ctx := t.Context()
	_, before, err := s.GetProfileAndCurrencies(ctx, id)
	if err != nil {
		t.Fatal(err)
	}
	svc := shop.NewMonetizationService(s, verifiedOrder{}, "")
	for i := 0; i < 2; i++ {
		_, after, _, err := svc.VerifyAndFulfillGooglePlay(ctx, id, "com.galatama.starter_pack", id)
		if err != nil {
			t.Fatal(err)
		}
		if after.TicketBalance-before.TicketBalance != 3 || after.DiamondBalance-before.DiamondBalance != 80 {
			t.Fatalf("incorrect starter pack after attempt %d", i+1)
		}
	}
}
