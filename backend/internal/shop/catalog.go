package shop

import (
	"context"
	"errors"
	"strings"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/economy"
)

var (
	ErrItemNotFound     = errors.New("catalog item not found")
	ErrAlreadyOwned     = errors.New("equipment item already owned")
	ErrLevelTooLow      = errors.New("player level too low for this equipment")
	ErrNotPurchasable   = errors.New("item cannot be purchased with selected currency")
	ErrInvalidQuantity  = errors.New("purchase quantity must be between 1 and 50")
)

const (
	TicketGoldPrice    int64 = 1500
	TicketDiamondPrice int64 = 15
	VIP7DayDiamonds    int64 = 50
	VIP30DayDiamonds   int64 = 160
)

type Service struct {
	store   database.Store
	economy *economy.Service
}

func NewService(store database.Store, econ *economy.Service) *Service {
	return &Service{store: store, economy: econ}
}

func (s *Service) BuyEquipment(
	ctx context.Context,
	userID string,
	equipmentID string,
	payCurrency database.CurrencyType,
	idempotencyKey string,
) (*database.Currencies, error) {
	equipmentID = strings.TrimSpace(equipmentID)
	catalog, err := s.store.ListEquipmentCatalog(ctx)
	if err != nil {
		return nil, err
	}
	var target *database.EquipmentItem
	for i := range catalog {
		if catalog[i].ID == equipmentID {
			target = &catalog[i]
			break
		}
	}
	if target == nil {
		return nil, ErrItemNotFound
	}

	prof, _, err := s.store.GetProfileAndCurrencies(ctx, userID)
	if err != nil {
		return nil, err
	}
	if prof.Level < target.MinLevel {
		return nil, ErrLevelTooLow
	}

	owned, err := s.store.ListOwnedEquipment(ctx, userID)
	if err != nil {
		return nil, err
	}
	for _, o := range owned {
		if o.EquipmentID == equipmentID {
			return nil, ErrAlreadyOwned
		}
	}

	var price int64
	switch payCurrency {
	case database.CurrencyGold:
		price = target.GoldPrice
	case database.CurrencyDiamond:
		price = target.DiamondPrice
	default:
		return nil, ErrNotPurchasable
	}
	if price <= 0 {
		return nil, ErrNotPurchasable
	}

	txRec, updatedCurr, err := s.economy.SpendCurrency(ctx, userID, idempotencyKey, payCurrency, price, "shop_buy_equipment", "equipment", equipmentID)
	if err != nil {
		return nil, err
	}
	if txRec != nil && txRec.IdempotentReplay {
		return updatedCurr, nil
	}
	if err := s.store.GrantEquipmentOwnership(ctx, userID, equipmentID, "shop"); err != nil && !errors.Is(err, database.ErrConflict) {
		return nil, err
	}
	return updatedCurr, nil
}

// RepairEquipment restores an owned equipment item back to full durability for a fair server-calculated Gold service fee.
func (s *Service) RepairEquipment(
	ctx context.Context,
	userID string,
	equipmentID string,
	idempotencyKey string,
) (*database.OwnedEquipment, *database.Currencies, int64, error) {
	equipmentID = strings.TrimSpace(equipmentID)
	catalog, err := s.store.ListEquipmentCatalog(ctx)
	if err != nil {
		return nil, nil, 0, err
	}
	var target *database.EquipmentItem
	for i := range catalog {
		if catalog[i].ID == equipmentID {
			target = &catalog[i]
			break
		}
	}
	if target == nil {
		return nil, nil, 0, ErrItemNotFound
	}

	owned, err := s.store.ListOwnedEquipment(ctx, userID)
	if err != nil {
		return nil, nil, 0, err
	}
	var curOwned *database.OwnedEquipment
	for i := range owned {
		if owned[i].EquipmentID == equipmentID {
			curOwned = &owned[i]
			break
		}
	}
	if curOwned == nil {
		return nil, nil, 0, errors.New("equipment not owned by player")
	}
	missing := target.DurabilityMax - curOwned.DurabilityCurrent
	if missing <= 0 {
		_, curr, errP := s.store.GetProfileAndCurrencies(ctx, userID)
		return curOwned, curr, 0, errP
	}

	cost := int64(missing) * 2
	if cost < 15 {
		cost = 15
	}
	txRec, updatedCurr, err := s.economy.SpendCurrency(ctx, userID, idempotencyKey, database.CurrencyGold, cost, "shop_repair_equipment", "equipment", equipmentID)
	if err != nil {
		return nil, nil, 0, err
	}
	if txRec != nil && txRec.IdempotentReplay {
		return curOwned, updatedCurr, 0, nil
	}
	repaired, err := s.store.AdjustEquipmentDurability(ctx, userID, equipmentID, missing)
	if err != nil {
		return nil, nil, 0, err
	}
	return repaired, updatedCurr, cost, nil
}

func (s *Service) BuyBaitIngredient(
	ctx context.Context,
	userID string,
	ingredientID string,
	quantity int,
	idempotencyKey string,
) (*database.InventoryStack, *database.Currencies, error) {
	if quantity < 1 || quantity > 50 {
		return nil, nil, ErrInvalidQuantity
	}
	ingredientID = strings.TrimSpace(ingredientID)
	ings, err := s.store.ListBaitIngredients(ctx)
	if err != nil {
		return nil, nil, err
	}
	var found *database.BaitIngredient
	for i := range ings {
		if ings[i].ID == ingredientID {
			found = &ings[i]
			break
		}
	}
	if found == nil {
		return nil, nil, ErrItemNotFound
	}

	totalCost := found.GoldPrice * int64(quantity)
	txRec, curr, err := s.economy.SpendCurrency(ctx, userID, idempotencyKey, database.CurrencyGold, totalCost, "shop_buy_ingredient", "ingredient", ingredientID)
	if err != nil {
		return nil, nil, err
	}
	if txRec != nil && txRec.IdempotentReplay {
		// Prevent duplicate inventory grant on idempotent purchase retry!
		inv, _ := s.store.ListPlayerInventory(ctx, userID)
		for i := range inv {
			if inv[i].ItemType == "bait_ingredient" && inv[i].ItemID == ingredientID {
				stCopy := inv[i]
				return &stCopy, curr, nil
			}
		}
		return &database.InventoryStack{UserID: userID, ItemType: "bait_ingredient", ItemID: ingredientID}, curr, nil
	}
	st, err := s.store.AdjustInventoryItem(ctx, userID, "bait_ingredient", ingredientID, quantity, nil)
	if err != nil {
		return nil, nil, err
	}
	return st, curr, nil
}

func (s *Service) BuyTickets(
	ctx context.Context,
	userID string,
	count int,
	payCurrency database.CurrencyType,
	idempotencyKey string,
) (*database.Currencies, error) {
	if count < 1 || count > 20 {
		return nil, ErrInvalidQuantity
	}
	var cost int64
	switch payCurrency {
	case database.CurrencyGold:
		cost = TicketGoldPrice * int64(count)
	case database.CurrencyDiamond:
		cost = TicketDiamondPrice * int64(count)
	default:
		return nil, ErrNotPurchasable
	}

	if _, _, err := s.economy.SpendCurrency(ctx, userID, idempotencyKey+":spend", payCurrency, cost, "shop_buy_tickets", "tickets", ""); err != nil {
		return nil, err
	}
	_, curr, err := s.economy.GrantCurrency(ctx, userID, idempotencyKey+":grant", database.CurrencyTicket, int64(count), "shop_buy_tickets", "tickets", "")
	return curr, err
}

func (s *Service) BuyVIPPass(
	ctx context.Context,
	userID string,
	days int,
	idempotencyKey string,
) (*database.PlayerProfile, *database.Currencies, error) {
	var cost int64
	switch days {
	case 7:
		cost = VIP7DayDiamonds
	case 30:
		cost = VIP30DayDiamonds
	default:
		return nil, nil, errors.New("vip duration must be 7 or 30 days")
	}
	txRec, curr, err := s.economy.SpendCurrency(ctx, userID, idempotencyKey, database.CurrencyDiamond, cost, "vip_pass", "vip_days", "")
	if err != nil {
		return nil, nil, err
	}
	if txRec != nil && txRec.IdempotentReplay {
		prof, _, errP := s.store.GetProfileAndCurrencies(ctx, userID)
		return prof, curr, errP
	}
	now := time.Now().UTC()
	base := now
	if curProf, _, errP := s.store.GetProfileAndCurrencies(ctx, userID); errP == nil && curProf != nil && curProf.VIPExpiresAt != nil && curProf.VIPExpiresAt.After(base) {
		base = *curProf.VIPExpiresAt
	}
	expires := base.Add(time.Duration(days) * 24 * time.Hour)
	prof, err := s.store.SetVIPStatus(ctx, userID, 1, expires)
	return prof, curr, err
}
