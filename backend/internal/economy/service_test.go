package economy

import (
	"context"
	"sync"
	"testing"

	"galatama/backend/internal/database"
)

func TestEconomyGrantSpendAndIdempotency(t *testing.T) {
	ctx := context.Background()
	store := database.NewMemoryStore()
	svc := NewService(store)

	u, _, _, err := store.CreateGuestUser(ctx, "usr_econ_1", "dev_econ_1", "hash_econ_1", "EconTester", "ref_econ_1")
	if err != nil {
		t.Fatalf("create user: %v", err)
	}
	bal0, err := svc.GetBalances(ctx, u.ID)
	if err != nil {
		t.Fatalf("get balances: %v", err)
	}

	// Missing idempotency key & negative amounts rejected
	if _, _, err := svc.GrantCurrency(ctx, u.ID, "", database.CurrencyGold, 100, "test", "t", "1"); err != ErrMissingIdempotencyKey {
		t.Fatalf("expected ErrMissingIdempotencyKey, got %v", err)
	}
	if _, _, err := svc.GrantCurrency(ctx, u.ID, "k1", database.CurrencyGold, 0, "test", "t", "1"); err != ErrNegativeGrant {
		t.Fatalf("expected ErrNegativeGrant, got %v", err)
	}
	if _, _, err := svc.SpendCurrency(ctx, u.ID, "", database.CurrencyGold, 10, "test", "t", "1"); err != ErrMissingIdempotencyKey {
		t.Fatalf("expected ErrMissingIdempotencyKey on spend, got %v", err)
	}
	if _, _, err := svc.SpendCurrency(ctx, u.ID, "k2", database.CurrencyGold, -5, "test", "t", "1"); err != ErrNegativeSpend {
		t.Fatalf("expected ErrNegativeSpend, got %v", err)
	}

	// Grant + Idempotent Replay must not double-credit
	_, b1, err := svc.GrantCurrency(ctx, u.ID, "grant_unique_1", database.CurrencyGold, 250, "reward", "quest", "q1")
	if err != nil || b1.GoldBalance != bal0.GoldBalance+250 {
		t.Fatalf("unexpected grant result: err=%v bal=%+v", err, b1)
	}
	_, bReplay, err := svc.GrantCurrency(ctx, u.ID, "grant_unique_1", database.CurrencyGold, 250, "reward", "quest", "q1")
	if err != nil || bReplay.GoldBalance != b1.GoldBalance {
		t.Fatalf("idempotent replay duplicated gold: got %d want %d", bReplay.GoldBalance, b1.GoldBalance)
	}

	// Spend + Insufficient funds protection
	_, b2, err := svc.SpendCurrency(ctx, u.ID, "spend_unique_1", database.CurrencyGold, 150, "shop", "item", "i1")
	if err != nil || b2.GoldBalance != b1.GoldBalance-150 {
		t.Fatalf("unexpected spend result: err=%v bal=%+v", err, b2)
	}
	if _, _, err := svc.SpendCurrency(ctx, u.ID, "spend_too_much", database.CurrencyGold, 999999, "shop", "item", "i2"); err == nil {
		t.Fatalf("expected insufficient funds error")
	}

	// Concurrent race safety
	var wg sync.WaitGroup
	for i := 0; i < 12; i++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			_, _, _ = svc.GrantCurrency(ctx, u.ID, "conc_grant_"+string(rune('a'+idx)), database.CurrencyGold, 10, "race", "t", "r")
		}(i)
	}
	wg.Wait()
	finalBal, _ := svc.GetBalances(ctx, u.ID)
	if finalBal.GoldBalance != b2.GoldBalance+120 {
		t.Fatalf("concurrent grant mismatch: got %d want %d", finalBal.GoldBalance, b2.GoldBalance+120)
	}
}
