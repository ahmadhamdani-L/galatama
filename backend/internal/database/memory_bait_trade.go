package database

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"sort"
	"strings"
	"time"
)

func newTradeUUID() string {
	var b [16]byte
	_, _ = rand.Read(b[:])
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	h := hex.EncodeToString(b[:])
	return h[0:8] + "-" + h[8:12] + "-" + h[12:16] + "-" + h[16:20] + "-" + h[20:32]
}

func (m *MemoryStore) adjustInventoryLocked(userID, itemType, itemID string, delta int) error {
	if m.inventory[userID] == nil {
		m.inventory[userID] = make(map[string]*InventoryStack)
	}
	key := itemType + ":" + itemID
	st, ok := m.inventory[userID][key]
	if !ok {
		if delta < 0 {
			return ErrInsufficientFunds
		}
		st = &InventoryStack{
			UserID:   userID,
			ItemType: itemType,
			ItemID:   itemID,
			Quantity: 0,
		}
		m.inventory[userID][key] = st
	}
	next := st.Quantity + delta
	if next < 0 {
		return ErrInsufficientFunds
	}
	st.Quantity = next
	st.UpdatedAt = time.Now().UTC()
	return nil
}

func (m *MemoryStore) displayNameLocked(uid string) string {
	if p, ok := m.profiles[uid]; ok && p != nil {
		return p.DisplayName
	}
	return uid
}

func (m *MemoryStore) GiftBaitAtomic(_ context.Context, fromUserID, toUserID, itemType, itemID string, qty int, note string) (*BaitTradeRecord, error) {
	if qty <= 0 || qty > 50 || fromUserID == toUserID {
		return nil, ErrInvalidAmount
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.users[toUserID]; !ok {
		return nil, ErrNotFound
	}
	if err := m.adjustInventoryLocked(fromUserID, itemType, itemID, -qty); err != nil {
		return nil, err
	}
	if err := m.adjustInventoryLocked(toUserID, itemType, itemID, qty); err != nil {
		_ = m.adjustInventoryLocked(fromUserID, itemType, itemID, qty)
		return nil, err
	}
	now := time.Now().UTC()
	rec := &BaitTradeRecord{
		ID:              newTradeUUID(),
		FromUserID:      fromUserID,
		FromDisplayName: m.displayNameLocked(fromUserID),
		ToUserID:        toUserID,
		ToDisplayName:   m.displayNameLocked(toUserID),
		TradeType:       "gift",
		OfferItemType:   itemType,
		OfferItemID:     itemID,
		OfferQty:        qty,
		Status:          "completed",
		Note:            strings.TrimSpace(note),
		CreatedAt:       now,
		ResolvedAt:      &now,
	}
	m.baitTrades[rec.ID] = rec
	cp := *rec
	return &cp, nil
}

func (m *MemoryStore) CreateBaitBarterAtomic(_ context.Context, fromUserID, toUserID, offerType, offerID string, offerQty int, reqType, reqID string, reqQty int, note string) (*BaitTradeRecord, error) {
	if offerQty <= 0 || offerQty > 50 || reqQty <= 0 || reqQty > 50 || fromUserID == toUserID {
		return nil, ErrInvalidAmount
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.users[toUserID]; !ok {
		return nil, ErrNotFound
	}
	// Escrow offered bait immediately so sender cannot double-spend while pending
	if err := m.adjustInventoryLocked(fromUserID, offerType, offerID, -offerQty); err != nil {
		return nil, err
	}
	now := time.Now().UTC()
	rec := &BaitTradeRecord{
		ID:              newTradeUUID(),
		FromUserID:      fromUserID,
		FromDisplayName: m.displayNameLocked(fromUserID),
		ToUserID:        toUserID,
		ToDisplayName:   m.displayNameLocked(toUserID),
		TradeType:       "barter",
		OfferItemType:   offerType,
		OfferItemID:     offerID,
		OfferQty:        offerQty,
		RequestItemType: reqType,
		RequestItemID:   reqID,
		RequestQty:      reqQty,
		Status:          "pending",
		Note:            strings.TrimSpace(note),
		CreatedAt:       now,
	}
	m.baitTrades[rec.ID] = rec
	cp := *rec
	return &cp, nil
}

func (m *MemoryStore) AcceptBaitBarterAtomic(_ context.Context, tradeID, actingUserID string) (*BaitTradeRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	rec, ok := m.baitTrades[tradeID]
	if !ok {
		return nil, ErrNotFound
	}
	if rec.Status != "pending" {
		return nil, ErrConflict
	}
	if rec.ToUserID != actingUserID {
		return nil, ErrConflict
	}
	// Atomically deduct requested bait from recipient, then credit both sides
	if err := m.adjustInventoryLocked(rec.ToUserID, rec.RequestItemType, rec.RequestItemID, -rec.RequestQty); err != nil {
		return nil, err
	}
	_ = m.adjustInventoryLocked(rec.ToUserID, rec.OfferItemType, rec.OfferItemID, rec.OfferQty)
	_ = m.adjustInventoryLocked(rec.FromUserID, rec.RequestItemType, rec.RequestItemID, rec.RequestQty)
	now := time.Now().UTC()
	rec.Status = "completed"
	rec.ResolvedAt = &now
	cp := *rec
	return &cp, nil
}

func (m *MemoryStore) DeclineBaitBarterAtomic(_ context.Context, tradeID, actingUserID string) (*BaitTradeRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	rec, ok := m.baitTrades[tradeID]
	if !ok {
		return nil, ErrNotFound
	}
	if rec.Status != "pending" {
		return nil, ErrConflict
	}
	if rec.ToUserID != actingUserID && rec.FromUserID != actingUserID {
		return nil, ErrConflict
	}
	// Refund escrowed offer back to sender atomically
	_ = m.adjustInventoryLocked(rec.FromUserID, rec.OfferItemType, rec.OfferItemID, rec.OfferQty)
	now := time.Now().UTC()
	if actingUserID == rec.FromUserID {
		rec.Status = "cancelled"
	} else {
		rec.Status = "declined"
	}
	rec.ResolvedAt = &now
	cp := *rec
	return &cp, nil
}

func (m *MemoryStore) ListBaitTradesForUser(_ context.Context, userID string, limit int) ([]BaitTradeRecord, error) {
	if limit <= 0 || limit > 50 {
		limit = 25
	}
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]BaitTradeRecord, 0)
	for _, rec := range m.baitTrades {
		if rec.FromUserID == userID || rec.ToUserID == userID {
			cp := *rec
			cp.FromDisplayName = m.displayNameLocked(rec.FromUserID)
			cp.ToDisplayName = m.displayNameLocked(rec.ToUserID)
			out = append(out, cp)
		}
	}
	sort.Slice(out, func(i, j int) bool {
		return out[i].CreatedAt.After(out[j].CreatedAt)
	})
	if len(out) > limit {
		out = out[:limit]
	}
	return out, nil
}
