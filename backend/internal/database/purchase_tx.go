package database

import (
	"context"
	"maps"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// Only purchase operations use this scope. Passing the context through the Store
// interface preserves wrappers (including retries, telemetry and fault injection).
type purchaseScope struct{}

type purchaseDB interface {
	Begin(context.Context) (pgx.Tx, error)
	QueryRow(context.Context, string, ...any) pgx.Row
	Query(context.Context, string, ...any) (pgx.Rows, error)
	Exec(context.Context, string, ...any) (pgconn.CommandTag, error)
}

func (s *PostgresStore) purchaseDB(ctx context.Context) purchaseDB {
	if tx, ok := ctx.Value(purchaseScope{}).(pgx.Tx); ok {
		return tx
	}
	return s.pool
}

// Lock the player's profile before reading quotas or the VIP expiry. A nested
// Begin uses a pgx savepoint, so existing ledger helpers cannot commit early.
func (s *PostgresStore) WithPurchase(ctx context.Context, uid string, apply func(context.Context) error) error {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	var marker int
	if err = tx.QueryRow(ctx, "SELECT 1 FROM player_profiles WHERE user_id=$1 FOR UPDATE", uid).Scan(&marker); err != nil {
		return mapPgError(err)
	}
	if err = apply(context.WithValue(ctx, purchaseScope{}, tx)); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (m *MemoryStore) purchaseStore(ctx context.Context) *MemoryStore {
	if scope, ok := ctx.Value(purchaseScope{}).(*MemoryStore); ok {
		return scope
	}
	return m
}

func copyItems[T any](items map[string]*T) map[string]*T {
	out := make(map[string]*T, len(items))
	for k, item := range items {
		v := *item
		out[k] = &v
	}
	return out
}

// Stage one player's mutable records under the store lock. Order and ledger
// entries are immutable after insertion and can be shared between snapshots.
func (m *MemoryStore) WithPurchase(ctx context.Context, uid string, apply func(context.Context) error) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.profiles[uid] == nil || m.currencies[uid] == nil {
		return ErrNotFound
	}
	stage := &MemoryStore{
		profiles:         map[string]*PlayerProfile{uid: cloneProfile(m.profiles[uid])},
		currencies:       map[string]*Currencies{uid: cloneCurrencies(m.currencies[uid])},
		ownedEquipment:   map[string]map[string]*OwnedEquipment{uid: copyItems(m.ownedEquipment[uid])},
		inventory:        map[string]map[string]*InventoryStack{uid: copyItems(m.inventory[uid])},
		equipmentCatalog: m.equipmentCatalog, catchesByUser: m.catchesByUser,
		txByIdempKey: maps.Clone(m.txByIdempKey), purchasesByOrder: maps.Clone(m.purchasesByOrder),
		purchasesByToken: maps.Clone(m.purchasesByToken), adTicketStates: maps.Clone(m.adTicketStates),
		doubledCatches: maps.Clone(m.doubledCatches),
	}
	if err := apply(context.WithValue(ctx, purchaseScope{}, stage)); err != nil {
		return err
	}
	if err := ctx.Err(); err != nil {
		return err
	}
	m.profiles[uid], m.currencies[uid] = stage.profiles[uid], stage.currencies[uid]
	m.inventory[uid], m.ownedEquipment[uid] = stage.inventory[uid], stage.ownedEquipment[uid]
	m.txByIdempKey, m.purchasesByOrder, m.purchasesByToken = stage.txByIdempKey, stage.purchasesByOrder, stage.purchasesByToken
	m.adTicketStates, m.doubledCatches = stage.adTicketStates, stage.doubledCatches
	return nil
}

func (s *PostgresStore) ClaimAdCatch(ctx context.Context, userID, catch string) (bool, error) {
	tag, err := s.purchaseDB(ctx).Exec(ctx, "INSERT INTO ad_catch_claims(user_id,catch_ref) VALUES($1,$2) ON CONFLICT DO NOTHING", userID, catch)
	return tag.RowsAffected() == 1, err
}
func (m *MemoryStore) ClaimAdCatch(ctx context.Context, userID, catch string) (bool, error) {
	m = m.purchaseStore(ctx)
	m.mu.Lock()
	defer m.mu.Unlock()
	key := userID + ":" + catch
	if m.doubledCatches[key] {
		return false, nil
	}
	m.doubledCatches[key] = true
	return true, nil
}
