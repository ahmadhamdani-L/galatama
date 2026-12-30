package database

import (
	"context"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
)

func pgAdjustInventoryTx(ctx context.Context, tx pgx.Tx, userID, itemType, itemID string, delta int) error {
	if delta < 0 {
		tag, err := tx.Exec(ctx, `
			UPDATE player_inventory
			SET quantity = quantity + $4, updated_at = NOW()
			WHERE user_id = $1 AND item_type = $2 AND item_id = $3 AND quantity + $4 >= 0
		`, userID, itemType, itemID, delta)
		if err != nil {
			return mapPgError(err)
		}
		if tag.RowsAffected() == 0 {
			return ErrInsufficientFunds
		}
		return nil
	}
	_, err := tx.Exec(ctx, `
		INSERT INTO player_inventory (user_id, item_type, item_id, quantity, metadata, updated_at)
		VALUES ($1, $2, $3, $4, '{}'::jsonb, NOW())
		ON CONFLICT (user_id, item_type, item_id)
		DO UPDATE SET quantity = player_inventory.quantity + EXCLUDED.quantity, updated_at = NOW()
	`, userID, itemType, itemID, delta)
	return mapPgError(err)
}

func (s *PostgresStore) GiftBaitAtomic(ctx context.Context, fromUserID, toUserID, itemType, itemID string, qty int, note string) (*BaitTradeRecord, error) {
	if qty <= 0 || qty > 50 || fromUserID == toUserID {
		return nil, ErrInvalidAmount
	}
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	if err := pgAdjustInventoryTx(ctx, tx, fromUserID, itemType, itemID, -qty); err != nil {
		return nil, err
	}
	if err := pgAdjustInventoryTx(ctx, tx, toUserID, itemType, itemID, qty); err != nil {
		return nil, err
	}
	now := time.Now().UTC()
	var rec BaitTradeRecord
	err = tx.QueryRow(ctx, `
		INSERT INTO bait_trades (from_user_id, to_user_id, trade_type, offer_item_type, offer_item_id, offer_qty, status, note, resolved_at)
		VALUES ($1, $2, 'gift', $3, $4, $5, 'completed', $6, $7)
		RETURNING id::text, from_user_id::text, to_user_id::text, trade_type, offer_item_type, offer_item_id, offer_qty,
		          request_item_type, request_item_id, request_qty, status, note, created_at, resolved_at
	`, fromUserID, toUserID, itemType, itemID, qty, strings.TrimSpace(note), now).Scan(
		&rec.ID, &rec.FromUserID, &rec.ToUserID, &rec.TradeType, &rec.OfferItemType, &rec.OfferItemID, &rec.OfferQty,
		&rec.RequestItemType, &rec.RequestItemID, &rec.RequestQty, &rec.Status, &rec.Note, &rec.CreatedAt, &rec.ResolvedAt,
	)
	if err != nil {
		return nil, mapPgError(err)
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	return &rec, nil
}

func (s *PostgresStore) CreateBaitBarterAtomic(ctx context.Context, fromUserID, toUserID, offerType, offerID string, offerQty int, reqType, reqID string, reqQty int, note string) (*BaitTradeRecord, error) {
	if offerQty <= 0 || offerQty > 50 || reqQty <= 0 || reqQty > 50 || fromUserID == toUserID {
		return nil, ErrInvalidAmount
	}
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	// Escrow sender's offered bait immediately
	if err := pgAdjustInventoryTx(ctx, tx, fromUserID, offerType, offerID, -offerQty); err != nil {
		return nil, err
	}
	var rec BaitTradeRecord
	err = tx.QueryRow(ctx, `
		INSERT INTO bait_trades (from_user_id, to_user_id, trade_type, offer_item_type, offer_item_id, offer_qty, request_item_type, request_item_id, request_qty, status, note)
		VALUES ($1, $2, 'barter', $3, $4, $5, $6, $7, $8, 'pending', $9)
		RETURNING id::text, from_user_id::text, to_user_id::text, trade_type, offer_item_type, offer_item_id, offer_qty,
		          request_item_type, request_item_id, request_qty, status, note, created_at, resolved_at
	`, fromUserID, toUserID, offerType, offerID, offerQty, reqType, reqID, reqQty, strings.TrimSpace(note)).Scan(
		&rec.ID, &rec.FromUserID, &rec.ToUserID, &rec.TradeType, &rec.OfferItemType, &rec.OfferItemID, &rec.OfferQty,
		&rec.RequestItemType, &rec.RequestItemID, &rec.RequestQty, &rec.Status, &rec.Note, &rec.CreatedAt, &rec.ResolvedAt,
	)
	if err != nil {
		return nil, mapPgError(err)
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	return &rec, nil
}

func (s *PostgresStore) AcceptBaitBarterAtomic(ctx context.Context, tradeID, actingUserID string) (*BaitTradeRecord, error) {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var rec BaitTradeRecord
	err = tx.QueryRow(ctx, `
		SELECT id::text, from_user_id::text, to_user_id::text, trade_type, offer_item_type, offer_item_id, offer_qty,
		       request_item_type, request_item_id, request_qty, status, note, created_at, resolved_at
		FROM bait_trades WHERE id = $1 FOR UPDATE
	`, tradeID).Scan(
		&rec.ID, &rec.FromUserID, &rec.ToUserID, &rec.TradeType, &rec.OfferItemType, &rec.OfferItemID, &rec.OfferQty,
		&rec.RequestItemType, &rec.RequestItemID, &rec.RequestQty, &rec.Status, &rec.Note, &rec.CreatedAt, &rec.ResolvedAt,
	)
	if err != nil {
		return nil, mapPgError(err)
	}
	if rec.Status != "pending" || rec.ToUserID != actingUserID {
		return nil, ErrConflict
	}
	if err := pgAdjustInventoryTx(ctx, tx, rec.ToUserID, rec.RequestItemType, rec.RequestItemID, -rec.RequestQty); err != nil {
		return nil, err
	}
	if err := pgAdjustInventoryTx(ctx, tx, rec.ToUserID, rec.OfferItemType, rec.OfferItemID, rec.OfferQty); err != nil {
		return nil, err
	}
	if err := pgAdjustInventoryTx(ctx, tx, rec.FromUserID, rec.RequestItemType, rec.RequestItemID, rec.RequestQty); err != nil {
		return nil, err
	}
	now := time.Now().UTC()
	_, err = tx.Exec(ctx, `UPDATE bait_trades SET status = 'completed', resolved_at = $2 WHERE id = $1`, tradeID, now)
	if err != nil {
		return nil, mapPgError(err)
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	rec.Status = "completed"
	rec.ResolvedAt = &now
	return &rec, nil
}

func (s *PostgresStore) DeclineBaitBarterAtomic(ctx context.Context, tradeID, actingUserID string) (*BaitTradeRecord, error) {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var rec BaitTradeRecord
	err = tx.QueryRow(ctx, `
		SELECT id::text, from_user_id::text, to_user_id::text, trade_type, offer_item_type, offer_item_id, offer_qty,
		       request_item_type, request_item_id, request_qty, status, note, created_at, resolved_at
		FROM bait_trades WHERE id = $1 FOR UPDATE
	`, tradeID).Scan(
		&rec.ID, &rec.FromUserID, &rec.ToUserID, &rec.TradeType, &rec.OfferItemType, &rec.OfferItemID, &rec.OfferQty,
		&rec.RequestItemType, &rec.RequestItemID, &rec.RequestQty, &rec.Status, &rec.Note, &rec.CreatedAt, &rec.ResolvedAt,
	)
	if err != nil {
		return nil, mapPgError(err)
	}
	if rec.Status != "pending" || (rec.ToUserID != actingUserID && rec.FromUserID != actingUserID) {
		return nil, ErrConflict
	}
	if err := pgAdjustInventoryTx(ctx, tx, rec.FromUserID, rec.OfferItemType, rec.OfferItemID, rec.OfferQty); err != nil {
		return nil, err
	}
	newStatus := "declined"
	if actingUserID == rec.FromUserID {
		newStatus = "cancelled"
	}
	now := time.Now().UTC()
	_, err = tx.Exec(ctx, `UPDATE bait_trades SET status = $2, resolved_at = $3 WHERE id = $1`, tradeID, newStatus, now)
	if err != nil {
		return nil, mapPgError(err)
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	rec.Status = newStatus
	rec.ResolvedAt = &now
	return &rec, nil
}

func (s *PostgresStore) ListBaitTradesForUser(ctx context.Context, userID string, limit int) ([]BaitTradeRecord, error) {
	if limit <= 0 || limit > 50 {
		limit = 25
	}
	rows, err := s.pool.Query(ctx, `
		SELECT bt.id::text, bt.from_user_id::text, COALESCE(pf.display_name, ''), bt.to_user_id::text, COALESCE(pt.display_name, ''),
		       bt.trade_type, bt.offer_item_type, bt.offer_item_id, bt.offer_qty,
		       bt.request_item_type, bt.request_item_id, bt.request_qty, bt.status, bt.note, bt.created_at, bt.resolved_at
		FROM bait_trades bt
		LEFT JOIN player_profiles pf ON pf.user_id = bt.from_user_id
		LEFT JOIN player_profiles pt ON pt.user_id = bt.to_user_id
		WHERE bt.from_user_id = $1 OR bt.to_user_id = $1
		ORDER BY bt.created_at DESC
		LIMIT $2
	`, userID, limit)
	if err != nil {
		return nil, mapPgError(err)
	}
	defer rows.Close()
	out := make([]BaitTradeRecord, 0)
	for rows.Next() {
		var r BaitTradeRecord
		if err := rows.Scan(
			&r.ID, &r.FromUserID, &r.FromDisplayName, &r.ToUserID, &r.ToDisplayName,
			&r.TradeType, &r.OfferItemType, &r.OfferItemID, &r.OfferQty,
			&r.RequestItemType, &r.RequestItemID, &r.RequestQty, &r.Status, &r.Note, &r.CreatedAt, &r.ResolvedAt,
		); err != nil {
			return nil, mapPgError(err)
		}
		out = append(out, r)
	}
	return out, nil
}
