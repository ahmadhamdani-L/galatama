package database

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"math"
	"sort"
	"strings"
	"time"
)

func (m *MemoryStore) seedStarterGearLocked(userID string, now time.Time) {
	if m.ownedEquipment[userID] == nil {
		m.ownedEquipment[userID] = make(map[string]*OwnedEquipment)
	}
	starters := []string{
		"rod_bamboo_starter",
		"reel_spin_1000",
		"line_mono_6lb",
		"hook_carbon_s6",
		"skin_angler_jacket_blue",
		"hat_cap_galatama",
	}
	for _, eqID := range starters {
		m.ownedEquipment[userID][eqID] = &OwnedEquipment{
			EquipmentID:       eqID,
			UserID:            userID,
			DurabilityCurrent: 100,
			UpgradeLevel:      0,
			AcquiredSource:    "starter",
			AcquiredAt:        now,
		}
	}
	if m.inventory[userID] == nil {
		m.inventory[userID] = make(map[string]*InventoryStack)
	}
	m.inventory[userID]["prepared_bait:bait_pelet_standar"] = &InventoryStack{
		UserID:    userID,
		ItemType:  "prepared_bait",
		ItemID:    "bait_pelet_standar",
		Quantity:  25,
		Affinity:  map[string]float64{"ikan_mas": 1.05, "lele_master": 1.08},
		UpdatedAt: now,
	}
	// Seed starter raw Galatama bait ingredients so anglers can mix & test recipes right away in Scene A
	for _, ingID := range []string{"ing_pelet_halus", "ing_tepung_pengikat", "ing_essen_lele", "ing_jagung_manis", "ing_vanili_wangi", "ing_cacing_kalung", "ing_tuna_deho", "ing_kacang_mede", "ing_roti_santan"} {
		qty := 4
		if ingID == "ing_cacing_kalung" || ingID == "ing_tuna_deho" || ingID == "ing_kacang_mede" || ingID == "ing_roti_santan" {
			qty = 2
		}
		m.inventory[userID]["bait_ingredient:"+ingID] = &InventoryStack{
			UserID:    userID,
			ItemType:  "bait_ingredient",
			ItemID:    ingID,
			Quantity:  qty,
			UpdatedAt: now,
		}
	}
}

func (m *MemoryStore) ListEquipmentCatalog(_ context.Context) ([]EquipmentItem, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]EquipmentItem, 0, len(m.equipmentCatalog))
	for _, it := range m.equipmentCatalog {
		out = append(out, it)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].ID < out[j].ID })
	return out, nil
}

func (m *MemoryStore) ListOwnedEquipment(_ context.Context, userID string) ([]OwnedEquipment, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	owned := m.ownedEquipment[userID]
	out := make([]OwnedEquipment, 0, len(owned))
	for _, it := range owned {
		out = append(out, *it)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].EquipmentID < out[j].EquipmentID })
	return out, nil
}

func (m *MemoryStore) GrantEquipmentOwnership(_ context.Context, userID, equipmentID, source string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	eq, ok := m.equipmentCatalog[equipmentID]
	if !ok {
		return ErrNotFound
	}
	if m.ownedEquipment[userID] == nil {
		m.ownedEquipment[userID] = make(map[string]*OwnedEquipment)
	}
	if _, exists := m.ownedEquipment[userID][equipmentID]; exists {
		return ErrConflict
	}
	m.ownedEquipment[userID][equipmentID] = &OwnedEquipment{
		EquipmentID:       equipmentID,
		UserID:            userID,
		DurabilityCurrent: eq.DurabilityMax,
		UpgradeLevel:      0,
		AcquiredSource:    source,
		AcquiredAt:        time.Now().UTC(),
	}
	return nil
}

func (m *MemoryStore) AdjustEquipmentDurability(ctx context.Context, userID, equipmentID string, delta int) (*OwnedEquipment, error) {
	m = m.purchaseStore(ctx)
	m.mu.Lock()
	defer m.mu.Unlock()
	eq, ok := m.equipmentCatalog[equipmentID]
	if !ok {
		return nil, ErrNotFound
	}
	ownedMap := m.ownedEquipment[userID]
	if ownedMap == nil || ownedMap[equipmentID] == nil {
		return nil, ErrNotFound
	}
	it := ownedMap[equipmentID]
	next := it.DurabilityCurrent + delta
	if next < 0 {
		next = 0
	}
	if eq.DurabilityMax > 0 && next > eq.DurabilityMax {
		next = eq.DurabilityMax
	}
	it.DurabilityCurrent = next
	cp := *it
	return &cp, nil
}

func (m *MemoryStore) EquipGearItem(_ context.Context, userID, equipmentID string) (*PlayerProfile, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	p, ok := m.profiles[userID]
	if !ok {
		return nil, ErrNotFound
	}
	eq, ok := m.equipmentCatalog[equipmentID]
	if !ok {
		return nil, ErrNotFound
	}
	if m.ownedEquipment[userID] == nil || m.ownedEquipment[userID][equipmentID] == nil {
		return nil, errors.New("equipment not owned by player")
	}
	switch eq.Category {
	case "rod":
		p.EquippedRodID = eq.ID
	case "reel":
		p.EquippedReelID = eq.ID
	case "line":
		p.EquippedLineID = eq.ID
	case "hook":
		p.EquippedHookID = eq.ID
	case "cosmetic":
		if eq.Stats["slot"] == "hat" {
			p.HatCosmetic = eq.Stats["hat_id"]
			if p.HatCosmetic == "" {
				p.HatCosmetic = strings.TrimPrefix(eq.ID, "hat_")
			}
		} else if eq.Stats["slot"] == "starlight" {
			p.StarlightCosmetic = eq.Stats["starlight_id"]
			if p.StarlightCosmetic == "" {
				p.StarlightCosmetic = strings.TrimPrefix(eq.ID, "cosmetic_")
			}
		} else {
			p.CharacterSkin = eq.Stats["skin_id"]
			if p.CharacterSkin == "" {
				p.CharacterSkin = strings.TrimPrefix(eq.ID, "skin_")
			}
		}
	default:
		return nil, errors.New("unsupported equipment category")
	}
	p.UpdatedAt = time.Now().UTC()
	return cloneProfile(p), nil
}

func (m *MemoryStore) ListBaitIngredients(_ context.Context) ([]BaitIngredient, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]BaitIngredient, 0, len(m.baitCatalog))
	for _, b := range m.baitCatalog {
		out = append(out, b)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].ID < out[j].ID })
	return out, nil
}

func (m *MemoryStore) ListPlayerInventory(_ context.Context, userID string) ([]InventoryStack, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	inv := m.inventory[userID]
	out := make([]InventoryStack, 0, len(inv))
	for _, st := range inv {
		if st.Quantity > 0 {
			out = append(out, *st)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].ItemID < out[j].ItemID })
	return out, nil
}

func (m *MemoryStore) AdjustInventoryItem(ctx context.Context, userID, itemType, itemID string, delta int, affinity map[string]float64) (*InventoryStack, error) {
	m = m.purchaseStore(ctx)
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.inventory[userID] == nil {
		m.inventory[userID] = make(map[string]*InventoryStack)
	}
	key := itemType + ":" + itemID
	st, exists := m.inventory[userID][key]
	if !exists {
		if delta < 0 {
			return nil, ErrInsufficientFunds
		}
		st = &InventoryStack{
			UserID:   userID,
			ItemType: itemType,
			ItemID:   itemID,
		}
		m.inventory[userID][key] = st
	}
	if st.Quantity+delta < 0 {
		return nil, ErrInsufficientFunds
	}
	st.Quantity += delta
	if len(affinity) > 0 {
		cpAff := make(map[string]float64, len(affinity))
		for k, v := range affinity {
			cpAff[k] = v
		}
		st.Affinity = cpAff
	}
	st.UpdatedAt = time.Now().UTC()
	cp := *st
	return &cp, nil
}

func (m *MemoryStore) SaveBaitRecipe(_ context.Context, rec BaitRecipe) (*BaitRecipe, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.recipes[rec.UserID] == nil {
		m.recipes[rec.UserID] = make(map[string]*BaitRecipe)
	}
	if rec.ID == "" {
		rec.ID = newRandomID("rcp_")
	}
	if rec.CreatedAt.IsZero() {
		rec.CreatedAt = time.Now().UTC()
	}
	cp := rec
	if len(rec.IngredientRatios) > 0 {
		cp.IngredientRatios = make(map[string]int, len(rec.IngredientRatios))
		for k, v := range rec.IngredientRatios {
			cp.IngredientRatios[k] = v
		}
	}
	key := rec.RecipeName
	if rec.BaitItemID != "" {
		key = rec.BaitItemID
	}
	if existing, ok := m.recipes[rec.UserID][key]; ok && existing != nil {
		cp.ID = existing.ID
		cp.TimesCrafted = existing.TimesCrafted + rec.TimesCrafted
	}
	m.recipes[rec.UserID][key] = &cp
	return &cp, nil
}

func (m *MemoryStore) ListBaitRecipes(_ context.Context, userID string) ([]BaitRecipe, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	rmap := m.recipes[userID]
	out := make([]BaitRecipe, 0, len(rmap))
	for _, r := range rmap {
		out = append(out, *r)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].RecipeName < out[j].RecipeName })
	return out, nil
}

func (m *MemoryStore) EquipBait(_ context.Context, userID, baitItemID string) (*PlayerProfile, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	p, ok := m.profiles[userID]
	if !ok {
		return nil, ErrNotFound
	}
	if baitItemID != "bait_pelet_standar" {
		st := m.inventory[userID]["prepared_bait:"+baitItemID]
		if st == nil || st.Quantity <= 0 {
			return nil, errors.New("prepared bait not in inventory")
		}
	}
	p.EquippedBaitID = baitItemID
	p.UpdatedAt = time.Now().UTC()
	return cloneProfile(p), nil
}

func (m *MemoryStore) SetVIPStatus(ctx context.Context, userID string, tier int, expiresAt time.Time) (*PlayerProfile, error) {
	m = m.purchaseStore(ctx)
	m.mu.Lock()
	defer m.mu.Unlock()
	p, ok := m.profiles[userID]
	if !ok {
		return nil, ErrNotFound
	}
	p.VIPTier = tier
	exp := expiresAt.UTC()
	p.VIPExpiresAt = &exp
	p.UpdatedAt = time.Now().UTC()
	return cloneProfile(p), nil
}

func (m *MemoryStore) RecordFishingAttempt(_ context.Context, attempt FishingAttempt) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if attempt.CreatedAt.IsZero() {
		attempt.CreatedAt = time.Now().UTC()
	}
	cp := attempt
	m.attempts[attempt.EncounterID] = &cp
	return nil
}

func (m *MemoryStore) RecordLandedCatch(_ context.Context, attempt FishingAttempt, catch CatchRecord, rewardIdempKey string) (*CatchRecord, *PlayerProfile, *Currencies, []AchievementRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	p, okP := m.profiles[catch.UserID]
	c, okC := m.currencies[catch.UserID]
	if !okP || !okC {
		return nil, nil, nil, nil, ErrNotFound
	}

	// Idempotent replay protection on encounter_id
	if existingCatch, exists := m.catches[catch.EncounterID]; exists {
		cp := *existingCatch
		return &cp, cloneProfile(p), cloneCurrencies(c), m.listAchievementsLocked(catch.UserID), nil
	}

	now := time.Now().UTC()
	if attempt.CreatedAt.IsZero() {
		attempt.CreatedAt = now
	}
	attempt.Outcome = "landed"
	cpAtt := attempt
	m.attempts[attempt.EncounterID] = &cpAtt

	if catch.ID == "" {
		catch.ID = newRandomID("ct_")
	}
	if catch.CaughtAt.IsZero() {
		catch.CaughtAt = now
	}
	cpCatch := catch
	m.catches[catch.EncounterID] = &cpCatch
	m.catchesByUser[catch.UserID] = append(m.catchesByUser[catch.UserID], &cpCatch)

	// Update profile progression
	p.TotalCatches++
	if catch.WeightKg > p.HeaviestCatchKg {
		p.HeaviestCatchKg = math.Round(catch.WeightKg*1000) / 1000
	}
	p.XP += int64(catch.XPAwarded)
	p.Level = LevelForXP(p.XP)
	p.UpdatedAt = now

	// Idempotent Gold grant
	if catch.GoldAwarded > 0 && rewardIdempKey != "" {
		if _, dup := m.txByIdempKey[rewardIdempKey]; !dup {
			c.GoldBalance += catch.GoldAwarded
			c.Version++
			c.UpdatedAt = now
			m.txByIdempKey[rewardIdempKey] = &CurrencyTransaction{
				ID:             newRandomID("tx_"),
				UserID:         catch.UserID,
				IdempotencyKey: rewardIdempKey,
				Currency:       CurrencyGold,
				Delta:          catch.GoldAwarded,
				BalanceAfter:   c.GoldBalance,
				Reason:         "landed_catch",
				ReferenceType:  "encounter",
				ReferenceID:    catch.EncounterID,
				CreatedAt:      now,
			}
		}
	}

	// Update milestones/achievements
	m.advanceAchievementLocked(catch.UserID, "first_catch", int64(p.TotalCatches), 1, now)
	m.advanceAchievementLocked(catch.UserID, "master_10_catches", int64(p.TotalCatches), 10, now)
	if catch.WeightKg >= 5.0 {
		m.advanceAchievementLocked(catch.UserID, "babon_hunter_5kg", 1, 1, now)
	}

	return &cpCatch, cloneProfile(p), cloneCurrencies(c), m.listAchievementsLocked(catch.UserID), nil
}

func (m *MemoryStore) advanceAchievementLocked(userID, code string, val, target int64, now time.Time) {
	if m.achievements[userID] == nil {
		m.achievements[userID] = make(map[string]*AchievementRecord)
	}
	rec, exists := m.achievements[userID][code]
	if !exists {
		rec = &AchievementRecord{
			AchievementCode: code,
			TargetValue:     target,
		}
		m.achievements[userID][code] = rec
	}
	if val > rec.ProgressValue {
		rec.ProgressValue = val
	}
	if rec.ProgressValue >= rec.TargetValue && rec.UnlockedAt == nil {
		t := now
		rec.UnlockedAt = &t
	}
}

func (m *MemoryStore) listAchievementsLocked(userID string) []AchievementRecord {
	amap := m.achievements[userID]
	out := make([]AchievementRecord, 0, len(amap))
	for _, r := range amap {
		out = append(out, *r)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].AchievementCode < out[j].AchievementCode })
	return out
}

func (m *MemoryStore) ListRecentCatches(ctx context.Context, userID string, limit int) ([]CatchRecord, error) {
	m = m.purchaseStore(ctx)
	if limit <= 0 {
		limit = 20
	}
	m.mu.RLock()
	defer m.mu.RUnlock()
	arr := m.catchesByUser[userID]
	out := make([]CatchRecord, 0, limit)
	for i := len(arr) - 1; i >= 0 && len(out) < limit; i-- {
		out = append(out, *arr[i])
	}
	return out, nil
}

func (m *MemoryStore) ListAchievements(_ context.Context, userID string) ([]AchievementRecord, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	return m.listAchievementsLocked(userID), nil
}

func (m *MemoryStore) CreateTournamentRecord(_ context.Context, t TournamentRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	cp := t
	m.tournaments[t.ID] = &cp
	return nil
}

func (m *MemoryStore) RegisterTournamentEntry(_ context.Context, tournamentID, userID string, station int, _ string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.tourneyEntries[tournamentID] == nil {
		m.tourneyEntries[tournamentID] = make(map[string]int)
	}
	m.tourneyEntries[tournamentID][userID] = station
	return nil
}

func (m *MemoryStore) FinalizeTournamentResults(_ context.Context, tournamentID string, results []TournamentResultRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, alreadyFinalized := m.tourneyResults[tournamentID]; alreadyFinalized {
		return nil
	}
	if t, ok := m.tournaments[tournamentID]; ok {
		t.Status = "completed"
	}
	cp := make([]TournamentResultRecord, len(results))
	copy(cp, results)
	m.tourneyResults[tournamentID] = cp
	if len(results) > 0 && results[0].FinalRank == 1 {
		if winner, ok := m.profiles[results[0].UserID]; ok {
			winner.TournamentsWon++
			m.advanceAchievementLocked(winner.UserID, "tournament_champion", int64(winner.TournamentsWon), 1, time.Now().UTC())
		}
	}
	return nil
}

func (m *MemoryStore) UpsertFriendRelation(_ context.Context, userID, targetUserID, status, initiatedBy string) error {
	if userID == targetUserID {
		return errors.New("cannot add yourself")
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	pUser, ok1 := m.profiles[userID]
	pTarget, ok2 := m.profiles[targetUserID]
	if !ok1 || !ok2 {
		return ErrNotFound
	}
	now := time.Now().UTC()
	if m.friends[userID] == nil {
		m.friends[userID] = make(map[string]*FriendRelationView)
	}
	if m.friends[targetUserID] == nil {
		m.friends[targetUserID] = make(map[string]*FriendRelationView)
	}
	m.friends[userID][targetUserID] = &FriendRelationView{
		FriendUserID: targetUserID,
		DisplayName:  pTarget.DisplayName,
		Status:       status,
		InitiatedBy:  initiatedBy,
		UpdatedAt:    now,
	}
	if status != "blocked" {
		m.friends[targetUserID][userID] = &FriendRelationView{
			FriendUserID: userID,
			DisplayName:  pUser.DisplayName,
			Status:       status,
			InitiatedBy:  initiatedBy,
			UpdatedAt:    now,
		}
	}
	return nil
}

func (m *MemoryStore) ListFriendRelations(_ context.Context, userID string) ([]FriendRelationView, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	fmap := m.friends[userID]
	out := make([]FriendRelationView, 0, len(fmap))
	for _, v := range fmap {
		out = append(out, *v)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].DisplayName < out[j].DisplayName })
	return out, nil
}

func (m *MemoryStore) IsBlockedBetween(_ context.Context, userA, userB string) (bool, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	if rel, ok := m.friends[userA][userB]; ok && rel.Status == "blocked" {
		return true, nil
	}
	if rel, ok := m.friends[userB][userA]; ok && rel.Status == "blocked" {
		return true, nil
	}
	return false, nil
}

func (m *MemoryStore) CreateClan(_ context.Context, clan ClanRecord) (*ClanRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, inClan := m.userClan[clan.LeaderUserID]; inClan {
		return nil, ErrConflict
	}
	tagUpper := strings.ToUpper(strings.TrimSpace(clan.Tag))
	for _, existing := range m.clans {
		if strings.EqualFold(existing.Tag, tagUpper) || strings.EqualFold(existing.Name, clan.Name) {
			return nil, ErrConflict
		}
	}
	if clan.ID == "" {
		clan.ID = newRandomID("cln_")
	}
	clan.Tag = tagUpper
	clan.MemberCount = 1
	clan.CreatedAt = time.Now().UTC()
	cp := clan
	m.clans[clan.ID] = &cp
	m.userClan[clan.LeaderUserID] = clan.ID
	m.userClanRole[clan.LeaderUserID] = "leader"
	if p, ok := m.profiles[clan.LeaderUserID]; ok {
		p.ClanTag = tagUpper
	}
	return &cp, nil
}

func (m *MemoryStore) JoinClan(_ context.Context, clanID, userID string) (*ClanRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, inClan := m.userClan[userID]; inClan {
		return nil, ErrConflict
	}
	cl, ok := m.clans[clanID]
	if !ok {
		return nil, ErrNotFound
	}
	if cl.MemberCount >= 50 {
		return nil, errors.New("clan is full")
	}
	cl.MemberCount++
	m.userClan[userID] = cl.ID
	m.userClanRole[userID] = "member"
	if p, ok := m.profiles[userID]; ok {
		p.ClanTag = cl.Tag
	}
	cp := *cl
	return &cp, nil
}

func (m *MemoryStore) LeaveClan(_ context.Context, userID string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	cid, ok := m.userClan[userID]
	if !ok {
		return ErrNotFound
	}
	delete(m.userClan, userID)
	delete(m.userClanRole, userID)
	if p, okP := m.profiles[userID]; okP {
		p.ClanTag = ""
	}
	if cl, okC := m.clans[cid]; okC {
		cl.MemberCount--
		if cl.MemberCount <= 0 {
			delete(m.clans, cid)
		}
	}
	return nil
}

func (m *MemoryStore) GetPlayerClan(_ context.Context, userID string) (*ClanRecord, string, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	cid, ok := m.userClan[userID]
	if !ok {
		return nil, "", ErrNotFound
	}
	cl, ok := m.clans[cid]
	if !ok {
		return nil, "", ErrNotFound
	}
	cp := *cl
	return &cp, m.userClanRole[userID], nil
}

func (m *MemoryStore) ListClans(_ context.Context) ([]ClanRecord, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]ClanRecord, 0, len(m.clans))
	for _, cl := range m.clans {
		out = append(out, *cl)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].MemberCount > out[j].MemberCount })
	return out, nil
}

func (m *MemoryStore) RecordChatReport(_ context.Context, rep ChatReportRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if rep.ID == "" {
		rep.ID = fmt.Sprintf("rep_%d_%d", time.Now().UTC().UnixNano(), len(m.chatReports)+1)
	}
	if rep.Status == "" {
		rep.Status = "open"
	}
	if rep.CreatedAt.IsZero() {
		rep.CreatedAt = time.Now().UTC()
	}
	m.chatReports = append(m.chatReports, rep)
	return nil
}

func (m *MemoryStore) SetUserSuspended(_ context.Context, userID string, suspended bool, reason string) (*User, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	u, ok := m.users[userID]
	if !ok {
		return nil, ErrNotFound
	}
	u.IsSuspended = suspended
	if suspended {
		u.SuspensionReason = strings.TrimSpace(reason)
	} else {
		u.SuspensionReason = ""
	}
	u.UpdatedAt = time.Now().UTC()
	return cloneUser(u), nil
}

func (m *MemoryStore) ListUsersSummary(_ context.Context, limit int) ([]AdminUserSummary, error) {
	if limit <= 0 || limit > 200 {
		limit = 100
	}
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]AdminUserSummary, 0, len(m.users))
	for _, u := range m.users {
		row := AdminUserSummary{
			UserID:           u.ID,
			AuthProvider:     string(u.AuthProvider),
			IsSuspended:      u.IsSuspended,
			SuspensionReason: u.SuspensionReason,
			LastLoginAt:      u.LastLoginAt,
		}
		if p, ok := m.profiles[u.ID]; ok && p != nil {
			row.DisplayName = p.DisplayName
			row.Level = p.Level
			row.XP = p.XP
			row.TotalCatches = p.TotalCatches
			row.HeaviestCatchKg = math.Round(p.HeaviestCatchKg*1000) / 1000
		}
		out = append(out, row)
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].IsSuspended != out[j].IsSuspended {
			return out[i].IsSuspended
		}
		return out[i].LastLoginAt.After(out[j].LastLoginAt)
	})
	if len(out) > limit {
		out = out[:limit]
	}
	return out, nil
}

func (m *MemoryStore) ListChatReports(_ context.Context, limit int) ([]ChatReportRecord, error) {
	if limit <= 0 || limit > 200 {
		limit = 100
	}
	m.mu.RLock()
	defer m.mu.RUnlock()
	n := len(m.chatReports)
	out := make([]ChatReportRecord, 0, min(n, limit))
	for i := n - 1; i >= 0 && len(out) < limit; i-- {
		out = append(out, m.chatReports[i])
	}
	return out, nil
}

func (m *MemoryStore) ResolveChatReport(_ context.Context, reportID, status string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	clean := strings.TrimSpace(status)
	if clean == "" {
		clean = "resolved"
	}
	for i := range m.chatReports {
		if m.chatReports[i].ID == reportID {
			m.chatReports[i].Status = clean
			return nil
		}
	}
	return ErrNotFound
}

func (m *MemoryStore) RecordVerifiedPurchase(ctx context.Context, p PurchaseRecord, grantMut *CurrencyMutation) (*PurchaseRecord, *Currencies, error) {
	m = m.purchaseStore(ctx)
	m.mu.Lock()
	if existing, dup := m.purchasesByOrder[p.ExternalOrderID]; dup {
		if existing.UserID != p.UserID || existing.ProductSKU != p.ProductSKU {
			m.mu.Unlock()
			return nil, nil, ErrConflict
		}
		curr := cloneCurrencies(m.currencies[p.UserID])
		cp := *existing
		cp.IdempotentReplay = true
		m.mu.Unlock()
		return &cp, curr, nil
	}
	if _, dupTok := m.purchasesByToken[p.PurchaseTokenHash]; dupTok {
		m.mu.Unlock()
		return nil, nil, ErrConflict
	}
	m.mu.Unlock()

	var grantTxID string
	var updatedCurr *Currencies
	if grantMut != nil {
		tx, curr, err := m.ApplyCurrencyMutation(ctx, *grantMut)
		if err != nil {
			return nil, nil, err
		}
		grantTxID = tx.ID
		updatedCurr = curr
	} else {
		_, curr, err := m.GetProfileAndCurrencies(ctx, p.UserID)
		if err != nil {
			return nil, nil, err
		}
		updatedCurr = curr
	}

	m.mu.Lock()
	defer m.mu.Unlock()
	if p.ID == "" {
		p.ID = newRandomID("pur_")
	}
	p.GrantTxID = grantTxID
	p.Status = "fulfilled"
	p.CreatedAt = time.Now().UTC()
	cp := p
	m.purchasesByOrder[p.ExternalOrderID] = &cp
	m.purchasesByToken[p.PurchaseTokenHash] = &cp
	return &cp, updatedCurr, nil
}

func newRandomID(prefix string) string {
	var b [8]byte
	_, _ = rand.Read(b[:])
	return prefix + hex.EncodeToString(b[:])
}

func (m *MemoryStore) LoadRetentionState(_ context.Context, userID string) (*RetentionStateRecord, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	rec, ok := m.retentionStates[userID]
	if !ok {
		return nil, ErrNotFound
	}
	cp := *rec
	cp.ClaimedQuests = make(map[string]bool, len(rec.ClaimedQuests))
	for k, v := range rec.ClaimedQuests {
		cp.ClaimedQuests[k] = v
	}
	return &cp, nil
}

func (m *MemoryStore) SaveRetentionState(_ context.Context, rec RetentionStateRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	cp := rec
	cp.ClaimedQuests = make(map[string]bool, len(rec.ClaimedQuests))
	for k, v := range rec.ClaimedQuests {
		cp.ClaimedQuests[k] = v
	}
	m.retentionStates[rec.UserID] = &cp
	return nil
}

func (m *MemoryStore) LoadAdTicketState(ctx context.Context, userID string) (*AdTicketStateRecord, error) {
	m = m.purchaseStore(ctx)
	m.mu.RLock()
	defer m.mu.RUnlock()
	rec, ok := m.adTicketStates[userID]
	if !ok {
		return nil, ErrNotFound
	}
	cp := *rec
	return &cp, nil
}

func (m *MemoryStore) SaveAdTicketState(ctx context.Context, rec AdTicketStateRecord) error {
	m = m.purchaseStore(ctx)
	m.mu.Lock()
	defer m.mu.Unlock()
	cp := rec
	m.adTicketStates[rec.UserID] = &cp
	return nil
}

func (m *MemoryStore) HasPurchaseOrder(ctx context.Context, externalOrderID string) (bool, error) {
	m = m.purchaseStore(ctx)
	m.mu.RLock()
	defer m.mu.RUnlock()
	_, ok := m.purchasesByOrder[externalOrderID]
	return ok, nil
}

func (m *MemoryStore) UpdatePlayerProfileDisplay(_ context.Context, userID, displayName, avatarID string) (*PlayerProfile, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	p, ok := m.profiles[userID]
	if !ok {
		return nil, ErrNotFound
	}
	if clean := strings.TrimSpace(displayName); clean != "" {
		p.DisplayName = clean
	}
	if cleanAv := strings.TrimSpace(avatarID); cleanAv != "" {
		p.AvatarID = cleanAv
	}
	p.UpdatedAt = time.Now().UTC()
	return cloneProfile(p), nil
}

func (m *MemoryStore) UpdateCharacterAppearance(_ context.Context, userID, gender, hairstyle, hairColor, skinTone string, wearCap bool) (*PlayerProfile, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	p, ok := m.profiles[userID]
	if !ok {
		return nil, ErrNotFound
	}
	if gender != "" {
		p.Gender = gender
	}
	if hairstyle != "" {
		p.Hairstyle = hairstyle
	}
	if hairColor != "" {
		p.HairColor = hairColor
	}
	if skinTone != "" {
		p.SkinTone = skinTone
	}
	p.WearCap = wearCap
	p.UpdatedAt = time.Now().UTC()
	return cloneProfile(p), nil
}

func (m *MemoryStore) ListGlobalLeaderboard(_ context.Context, limit int) ([]GlobalRankEntry, error) {
	if limit <= 0 || limit > 100 {
		limit = 50
	}
	m.mu.RLock()
	defer m.mu.RUnlock()
	entries := make([]GlobalRankEntry, 0, len(m.profiles))
	for _, p := range m.profiles {
		entries = append(entries, GlobalRankEntry{
			UserID:          p.UserID,
			DisplayName:     p.DisplayName,
			AvatarID:        p.AvatarID,
			ClanTag:         p.ClanTag,
			Level:           p.Level,
			XP:              p.XP,
			TotalCatches:    p.TotalCatches,
			HeaviestCatchKg: math.Round(p.HeaviestCatchKg*1000) / 1000,
			TournamentsWon:  p.TournamentsWon,
			RankTier:        ComputeSeasonRankTier(p.HeaviestCatchKg, p.TotalCatches, p.XP),
		})
	}
	sort.Slice(entries, func(i, j int) bool {
		if entries[i].HeaviestCatchKg != entries[j].HeaviestCatchKg {
			return entries[i].HeaviestCatchKg > entries[j].HeaviestCatchKg
		}
		if entries[i].TotalCatches != entries[j].TotalCatches {
			return entries[i].TotalCatches > entries[j].TotalCatches
		}
		if entries[i].XP != entries[j].XP {
			return entries[i].XP > entries[j].XP
		}
		return entries[i].UserID < entries[j].UserID
	})
	if len(entries) > limit {
		entries = entries[:limit]
	}
	for i := range entries {
		entries[i].Rank = i + 1
	}
	return entries, nil
}

func (m *MemoryStore) ListPondBestCatches(_ context.Context) ([]PondRecordRow, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	best := make(map[string]PondRecordRow)
	for _, c := range m.catches {
		if !c.IsValidCatch || c.PondID == "" || c.WeightKg <= 0 {
			continue
		}
		cur, ok := best[c.PondID]
		if !ok || c.WeightKg > cur.WeightKg {
			holder := "Pemancing"
			if p, pok := m.profiles[c.UserID]; pok && p.DisplayName != "" {
				holder = p.DisplayName
			}
			station := 0
			if attempt := m.attempts[c.EncounterID]; attempt != nil {
				station = attempt.StationNumber
			}
			best[c.PondID] = PondRecordRow{
				PondID:      c.PondID,
				HolderName:  holder,
				SpeciesName: c.SpeciesName,
				WeightKg:    math.Round(c.WeightKg*1000) / 1000,
				StationID:   station,
				UpdatedUnix: c.CaughtAt.Unix(),
			}
		}
	}
	out := make([]PondRecordRow, 0, len(best))
	for _, r := range best {
		out = append(out, r)
	}
	return out, nil
}

func (m *MemoryStore) ListSeasonPassClaims(_ context.Context, userID, seasonID string) ([]SeasonPassClaim, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]SeasonPassClaim, 0)
	prefix := userID + "|" + seasonID + "|"
	for k, ok := range m.seasonPassClaims {
		if !ok || !strings.HasPrefix(k, prefix) {
			continue
		}
		parts := strings.Split(strings.TrimPrefix(k, prefix), "|")
		if len(parts) != 2 {
			continue
		}
		tier := 0
		for _, ch := range parts[0] {
			if ch >= '0' && ch <= '9' {
				tier = tier*10 + int(ch-'0')
			}
		}
		if tier >= 1 && tier <= 10 {
			out = append(out, SeasonPassClaim{UserID: userID, SeasonID: seasonID, Tier: tier, Track: parts[1]})
		}
	}
	return out, nil
}

func (m *MemoryStore) RecordSeasonPassClaim(_ context.Context, userID, seasonID string, tier int, track string) (bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.seasonPassClaims == nil {
		m.seasonPassClaims = make(map[string]bool)
	}
	key := fmt.Sprintf("%s|%s|%d|%s", userID, seasonID, tier, track)
	if m.seasonPassClaims[key] {
		return false, nil
	}
	m.seasonPassClaims[key] = true
	return true, nil
}

func (m *MemoryStore) ListClanWarStandings(_ context.Context, limit int) ([]ClanWarEntry, error) {
	if limit <= 0 || limit > 50 {
		limit = 25
	}
	m.mu.RLock()
	defer m.mu.RUnlock()
	entries := make([]ClanWarEntry, 0, len(m.clans))
	for _, cl := range m.clans {
		var memCnt, totCatches int
		var bestKg float64
		var memberBonus int64
		for uid, cid := range m.userClan {
			if cid != cl.ID {
				continue
			}
			memCnt++
			if p, ok := m.profiles[uid]; ok {
				totCatches += p.TotalCatches
				if p.HeaviestCatchKg > bestKg {
					bestKg = p.HeaviestCatchKg
				}
				memberBonus += p.XP/10 + int64(p.TotalCatches)*15
			}
		}
		if memCnt == 0 {
			memCnt = cl.MemberCount
		}
		entries = append(entries, ClanWarEntry{
			ClanID:          cl.ID,
			Tag:             cl.Tag,
			Name:            cl.Name,
			MemberCount:     memCnt,
			WarPoints:       cl.TotalClanPoints + memberBonus,
			TotalCatches:    totCatches,
			HeaviestCatchKg: math.Round(bestKg*1000) / 1000,
		})
	}
	sort.Slice(entries, func(i, j int) bool {
		if entries[i].WarPoints != entries[j].WarPoints {
			return entries[i].WarPoints > entries[j].WarPoints
		}
		if entries[i].HeaviestCatchKg != entries[j].HeaviestCatchKg {
			return entries[i].HeaviestCatchKg > entries[j].HeaviestCatchKg
		}
		return entries[i].ClanID < entries[j].ClanID
	})
	if len(entries) > limit {
		entries = entries[:limit]
	}
	for i := range entries {
		entries[i].Rank = i + 1
	}
	return entries, nil
}

// CraftBaitAtomic deducts ingredients, credits prepared_bait, and saves recipe metadata under a single mutex lock (B04).
func (m *MemoryStore) CraftBaitAtomic(_ context.Context, userID string, ingredients map[string]int, baitItemID string, batchQty int, affinity map[string]float64, rec BaitRecipe) (*InventoryStack, *BaitRecipe, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.inventory[userID] == nil {
		m.inventory[userID] = make(map[string]*InventoryStack)
	}
	for ingID, qty := range ingredients {
		if qty <= 0 {
			continue
		}
		st := m.inventory[userID]["bait_ingredient:"+ingID]
		if st == nil || st.Quantity < qty {
			return nil, nil, ErrInsufficientFunds
		}
	}
	now := time.Now().UTC()
	for ingID, qty := range ingredients {
		if qty <= 0 {
			continue
		}
		st := m.inventory[userID]["bait_ingredient:"+ingID]
		st.Quantity -= qty
		st.UpdatedAt = now
	}
	bKey := "prepared_bait:" + baitItemID
	crafted := m.inventory[userID][bKey]
	if crafted == nil {
		crafted = &InventoryStack{UserID: userID, ItemType: "prepared_bait", ItemID: baitItemID}
		m.inventory[userID][bKey] = crafted
	}
	crafted.Quantity += batchQty
	if len(affinity) > 0 {
		cpAff := make(map[string]float64, len(affinity))
		for k, v := range affinity {
			cpAff[k] = v
		}
		crafted.Affinity = cpAff
	}
	crafted.UpdatedAt = now

	if m.recipes[userID] == nil {
		m.recipes[userID] = make(map[string]*BaitRecipe)
	}
	if rec.ID == "" {
		rec.ID = newRandomID("rcp_")
	}
	if rec.CreatedAt.IsZero() {
		rec.CreatedAt = now
	}
	cpRec := rec
	cpRec.IngredientRatios = make(map[string]int, len(rec.IngredientRatios))
	for k, v := range rec.IngredientRatios {
		cpRec.IngredientRatios[k] = v
	}
	rKey := rec.BaitItemID
	if rKey == "" {
		rKey = rec.RecipeName
	}
	if existing, ok := m.recipes[userID][rKey]; ok && existing != nil {
		cpRec.ID = existing.ID
		cpRec.TimesCrafted = existing.TimesCrafted + rec.TimesCrafted
	}
	m.recipes[userID][rKey] = &cpRec
	cpStack := *crafted
	return &cpStack, &cpRec, nil
}

func (m *MemoryStore) EnqueueTournamentPayouts(_ context.Context, items []TournamentPayoutOutboxItem) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, it := range items {
		if it.IdempotencyKey == "" || it.Delta <= 0 {
			continue
		}
		if _, exists := m.payoutOutbox[it.IdempotencyKey]; !exists {
			m.payoutOutbox[it.IdempotencyKey] = it
		}
	}
	return nil
}

func (m *MemoryStore) DrainPendingTournamentPayouts(ctx context.Context, limit int) (int, int, error) {
	m.mu.RLock()
	pending := make([]TournamentPayoutOutboxItem, 0, len(m.payoutOutbox))
	for _, it := range m.payoutOutbox {
		pending = append(pending, it)
	}
	m.mu.RUnlock()
	if limit > 0 && len(pending) > limit {
		pending = pending[:limit]
	}
	delivered := 0
	for _, it := range pending {
		_, _, err := m.ApplyCurrencyMutation(ctx, CurrencyMutation{
			UserID:         it.UserID,
			IdempotencyKey: it.IdempotencyKey,
			Currency:       it.Currency,
			Delta:          it.Delta,
			Reason:         "tournament_prize",
			ReferenceType:  "tournament",
			ReferenceID:    it.TournamentID,
		})
		if err == nil {
			m.mu.Lock()
			delete(m.payoutOutbox, it.IdempotencyKey)
			m.mu.Unlock()
			delivered++
		}
	}
	m.mu.RLock()
	rem := len(m.payoutOutbox)
	m.mu.RUnlock()
	return delivered, rem, nil
}
