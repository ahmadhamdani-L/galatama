package economy

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"testing"

	"galatama/backend/internal/database"
)

func TestEconomyIdempotencyAndConcurrency(t *testing.T) {
	ctx := context.Background()
	store := database.NewMemoryStore()
	_, _, _, err := store.CreateGuestUser(ctx, "usr_econ_1", "gdev_1", "hash1", "PemancingSatu", "ref1")
	if err != nil {
		t.Fatalf("setup user: %v", err)
	}

	svc := NewService(store)

	// Replay same reward idempotency key 5 times -> balance must only increase once (+250 from starter 500 = 750)
	var firstTxID string
	for i := 0; i < 5; i++ {
		tx, bal, err := svc.GrantCurrency(ctx, "usr_econ_1", "catch_reward_enc_001", database.CurrencyGold, 250, "landed_catch", "encounter", "enc_001")
		if err != nil {
			t.Fatalf("grant attempt %d failed: %v", i, err)
		}
		if i == 0 {
			firstTxID = tx.ID
		} else if tx.ID != firstTxID {
			t.Fatalf("expected idempotent tx ID %s, got %s", firstTxID, tx.ID)
		}
		if bal.GoldBalance != 750 {
			t.Fatalf("expected idempotent gold balance 750, got %d", bal.GoldBalance)
		}
	}

	// Reject overspending beyond 750 gold
	if _, _, err := svc.SpendCurrency(ctx, "usr_econ_1", "buy_expensive_rod", database.CurrencyGold, 1000, "shop_purchase", "sku", "rod_pro"); !errors.Is(err, database.ErrInsufficientFunds) {
		t.Fatalf("expected ErrInsufficientFunds, got %v", err)
	}

	// Concurrent ticket spends: user starts with 3 tickets; 10 goroutines each try to spend 1 ticket with distinct keys -> exactly 3 succeed
	var wg sync.WaitGroup
	successes := 0
	var mu sync.Mutex
	for g := 0; g < 10; g++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			_, _, err := svc.SpendCurrency(ctx, "usr_econ_1", fmt.Sprintf("tourney_entry_%d", idx), database.CurrencyTicket, 1, "tournament_entry", "tourney", "t1")
			if err == nil {
				mu.Lock()
				successes++
				mu.Unlock()
			}
		}(g)
	}
	wg.Wait()
	if successes != 3 {
		t.Fatalf("expected exactly 3 ticket deductions to succeed, got %d", successes)
	}
	finalBal, _ := svc.GetBalances(ctx, "usr_econ_1")
	if finalBal.TicketBalance != 0 {
		t.Fatalf("expected 0 remaining tickets, got %d", finalBal.TicketBalance)
	}
}
