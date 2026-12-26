package economy

import (
	"context"
	"errors"
	"strings"

	"galatama/backend/internal/database"
)

var (
	ErrMissingIdempotencyKey = errors.New("idempotency key is required for all economy mutations")
	ErrNegativeGrant         = errors.New("grant amount must be strictly positive")
	ErrNegativeSpend         = errors.New("spend amount must be strictly positive")
)

// Service enforces server-authoritative Gold, Diamond, and Ticket mutations backed by PostgreSQL ACID transactions.
// Clients never submit raw balance updates; every reward or deduction passes an idempotency key to prevent duplicate grants or replays.
type Service struct {
	store database.Store
}

func NewService(store database.Store) *Service {
	return &Service{store: store}
}

func (s *Service) GetBalances(ctx context.Context, userID string) (*database.Currencies, error) {
	_, curr, err := s.store.GetProfileAndCurrencies(ctx, userID)
	return curr, err
}

func (s *Service) GrantCurrency(
	ctx context.Context,
	userID string,
	idempotencyKey string,
	currency database.CurrencyType,
	amount int64,
	reason string,
	refType string,
	refID string,
) (*database.CurrencyTransaction, *database.Currencies, error) {
	if strings.TrimSpace(idempotencyKey) == "" {
		return nil, nil, ErrMissingIdempotencyKey
	}
	if amount <= 0 {
		return nil, nil, ErrNegativeGrant
	}
	return s.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
		UserID:         userID,
		IdempotencyKey: strings.TrimSpace(idempotencyKey),
		Currency:       currency,
		Delta:          amount,
		Reason:         reason,
		ReferenceType:  refType,
		ReferenceID:    refID,
	})
}

func (s *Service) SpendCurrency(
	ctx context.Context,
	userID string,
	idempotencyKey string,
	currency database.CurrencyType,
	amount int64,
	reason string,
	refType string,
	refID string,
) (*database.CurrencyTransaction, *database.Currencies, error) {
	if strings.TrimSpace(idempotencyKey) == "" {
		return nil, nil, ErrMissingIdempotencyKey
	}
	if amount <= 0 {
		return nil, nil, ErrNegativeSpend
	}
	return s.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
		UserID:         userID,
		IdempotencyKey: strings.TrimSpace(idempotencyKey),
		Currency:       currency,
		Delta:          -amount,
		Reason:         reason,
		ReferenceType:  refType,
		ReferenceID:    refID,
	})
}
