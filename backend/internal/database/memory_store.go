package database

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"strings"
	"sync"
	"time"
)

// MemoryStore provides thread-safe in-memory persistence for local development and automated integration/load tests
// when DATABASE_URL is not configured. It enforces the exact same constraints, idempotency keys, and balance guards as PostgreSQL.
type MemoryStore struct {
	doubledCatches   map[string]bool
	mu               sync.RWMutex
	users            map[string]*User
	byGuestDev       map[string]string
	byGoogleSub      map[string]string
	byEmail          map[string]string
	profiles         map[string]*PlayerProfile
	currencies       map[string]*Currencies
	txByIdempKey     map[string]*CurrencyTransaction
	rooms            map[string]*RoomHistoryRecord
	equipmentCatalog map[string]EquipmentItem
	ownedEquipment   map[string]map[string]*OwnedEquipment // userID -> equipmentID -> OwnedEquipment
	baitCatalog      map[string]BaitIngredient
	inventory        map[string]map[string]*InventoryStack // userID -> itemType+":"+itemID -> stack
	recipes          map[string]map[string]*BaitRecipe     // userID -> recipeName -> recipe
	attempts         map[string]*FishingAttempt            // encounterID -> attempt
	catches          map[string]*CatchRecord               // encounterID -> catch
	catchesByUser    map[string][]*CatchRecord
	achievements     map[string]map[string]*AchievementRecord
	tournaments      map[string]*TournamentRecord
	tourneyEntries   map[string]map[string]int
	tourneyResults   map[string][]TournamentResultRecord
	friends          map[string]map[string]*FriendRelationView // userID -> friendID -> view
	clans            map[string]*ClanRecord
	userClan         map[string]string // userID -> clanID
	userClanRole     map[string]string // userID -> role
	chatReports      []ChatReportRecord
	purchasesByOrder map[string]*PurchaseRecord
	purchasesByToken map[string]*PurchaseRecord
	retentionStates  map[string]*RetentionStateRecord
	adTicketStates   map[string]*AdTicketStateRecord
	seasonPassClaims map[string]bool
	payoutOutbox     map[string]TournamentPayoutOutboxItem
	baitTrades       map[string]*BaitTradeRecord
}

func NewMemoryStore() *MemoryStore {
	eqMap := make(map[string]EquipmentItem)
	for _, it := range DefaultEquipmentCatalog() {
		eqMap[it.ID] = it
	}
	baitMap := make(map[string]BaitIngredient)
	for _, b := range DefaultBaitIngredients() {
		baitMap[b.ID] = b
	}
	return &MemoryStore{
		doubledCatches:   make(map[string]bool),
		users:            make(map[string]*User),
		byGuestDev:       make(map[string]string),
		byGoogleSub:      make(map[string]string),
		byEmail:          make(map[string]string),
		profiles:         make(map[string]*PlayerProfile),
		currencies:       make(map[string]*Currencies),
		txByIdempKey:     make(map[string]*CurrencyTransaction),
		rooms:            make(map[string]*RoomHistoryRecord),
		equipmentCatalog: eqMap,
		ownedEquipment:   make(map[string]map[string]*OwnedEquipment),
		baitCatalog:      baitMap,
		inventory:        make(map[string]map[string]*InventoryStack),
		recipes:          make(map[string]map[string]*BaitRecipe),
		attempts:         make(map[string]*FishingAttempt),
		catches:          make(map[string]*CatchRecord),
		catchesByUser:    make(map[string][]*CatchRecord),
		achievements:     make(map[string]map[string]*AchievementRecord),
		tournaments:      make(map[string]*TournamentRecord),
		tourneyEntries:   make(map[string]map[string]int),
		tourneyResults:   make(map[string][]TournamentResultRecord),
		friends:          make(map[string]map[string]*FriendRelationView),
		clans:            make(map[string]*ClanRecord),
		userClan:         make(map[string]string),
		userClanRole:     make(map[string]string),
		purchasesByOrder: make(map[string]*PurchaseRecord),
		purchasesByToken: make(map[string]*PurchaseRecord),
		retentionStates:  make(map[string]*RetentionStateRecord),
		adTicketStates:   make(map[string]*AdTicketStateRecord),
		seasonPassClaims: make(map[string]bool),
		payoutOutbox:     make(map[string]TournamentPayoutOutboxItem),
		baitTrades:       make(map[string]*BaitTradeRecord),
	}
}

func (m *MemoryStore) Mode() string                 { return "memory" }
func (m *MemoryStore) Ping(_ context.Context) error { return nil }
func (m *MemoryStore) Close() error                 { return nil }

func defaultProfile(userID, displayName string, now time.Time) *PlayerProfile {
	return &PlayerProfile{
		UserID:            userID,
		DisplayName:       displayName,
		AvatarID:          "avatar_default_01",
		CharacterSkin:     "angler_jacket_blue",
		HatCosmetic:       "cap_galatama",
		StarlightCosmetic: "starlight_green",
		Gender:            "male",
		Hairstyle:         "short",
		HairColor:         "jet_black",
		SkinTone:          "sawo_matang",
		WearCap:           true,
		Level:             1,
		XP:                0,
		VIPTier:           0,
		EquippedRodID:     "rod_bamboo_starter",
		EquippedReelID:    "reel_spin_1000",
		EquippedLineID:    "line_mono_6lb",
		EquippedHookID:    "hook_carbon_s6",
		EquippedBaitID:    "bait_pelet_standar",
		CreatedAt:         now,
		UpdatedAt:         now,
	}
}

func defaultCurrencies(userID string, now time.Time) *Currencies {
	return &Currencies{
		UserID:         userID,
		GoldBalance:    500,
		DiamondBalance: 0,
		TicketBalance:  3,
		Version:        1,
		UpdatedAt:      now,
	}
}

func (m *MemoryStore) CreateGuestUser(_ context.Context, userID, deviceID, secretHash, displayName, refreshHash string) (*User, *PlayerProfile, *Currencies, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	if _, exists := m.byGuestDev[deviceID]; exists {
		return nil, nil, nil, ErrConflict
	}
	now := time.Now().UTC()
	u := &User{
		ID:               userID,
		AuthProvider:     ProviderGuest,
		GuestDeviceID:    deviceID,
		GuestSecretHash:  secretHash,
		RefreshTokenHash: refreshHash,
		LastLoginAt:      now,
		CreatedAt:        now,
		UpdatedAt:        now,
	}
	p := defaultProfile(userID, displayName, now)
	c := defaultCurrencies(userID, now)

	m.users[userID] = u
	m.byGuestDev[deviceID] = userID
	m.profiles[userID] = p
	m.currencies[userID] = c
	m.seedStarterGearLocked(userID, now)

	return cloneUser(u), cloneProfile(p), cloneCurrencies(c), nil
}

func (m *MemoryStore) GetUserByID(_ context.Context, userID string) (*User, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	u, ok := m.users[userID]
	if !ok {
		return nil, ErrNotFound
	}
	return cloneUser(u), nil
}

func (m *MemoryStore) GetUserByGuestDevice(_ context.Context, deviceID string) (*User, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	id, ok := m.byGuestDev[deviceID]
	if !ok {
		return nil, ErrNotFound
	}
	u, ok := m.users[id]
	if !ok {
		return nil, ErrNotFound
	}
	return cloneUser(u), nil
}

func (m *MemoryStore) GetUserByGoogleSub(_ context.Context, googleSub string) (*User, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	id, ok := m.byGoogleSub[googleSub]
	if !ok {
		return nil, ErrNotFound
	}
	u, ok := m.users[id]
	if !ok {
		return nil, ErrNotFound
	}
	return cloneUser(u), nil
}

func (m *MemoryStore) CreateOrLoginGoogleUser(_ context.Context, newUserID, googleSub, email, displayName, refreshHash string) (*User, *PlayerProfile, *Currencies, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	now := time.Now().UTC()
	if existingID, ok := m.byGoogleSub[googleSub]; ok {
		u := m.users[existingID]
		if u.IsSuspended {
			return nil, nil, nil, ErrSuspended
		}
		u.RefreshTokenHash = refreshHash
		u.LastLoginAt = now
		u.UpdatedAt = now
		return cloneUser(u), cloneProfile(m.profiles[existingID]), cloneCurrencies(m.currencies[existingID]), nil
	}
	if email != "" {
		if _, exists := m.byEmail[email]; exists {
			return nil, nil, nil, ErrConflict
		}
	}

	u := &User{
		ID:               newUserID,
		AuthProvider:     ProviderGoogle,
		GoogleSub:        googleSub,
		Email:            email,
		RefreshTokenHash: refreshHash,
		LastLoginAt:      now,
		CreatedAt:        now,
		UpdatedAt:        now,
	}
	p := defaultProfile(newUserID, displayName, now)
	c := defaultCurrencies(newUserID, now)

	m.users[newUserID] = u
	m.byGoogleSub[googleSub] = newUserID
	if email != "" {
		m.byEmail[email] = newUserID
	}
	m.profiles[newUserID] = p
	m.currencies[newUserID] = c
	m.seedStarterGearLocked(newUserID, now)

	return cloneUser(u), cloneProfile(p), cloneCurrencies(c), nil
}

func (m *MemoryStore) LinkGuestToGoogle(_ context.Context, userID, googleSub, email string) (*User, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	u, ok := m.users[userID]
	if !ok {
		return nil, ErrNotFound
	}
	if u.GoogleSub != "" {
		if u.GoogleSub == googleSub {
			return cloneUser(u), nil
		}
		return nil, ErrAlreadyLinked
	}
	if ownerID, exists := m.byGoogleSub[googleSub]; exists && ownerID != userID {
		return nil, ErrConflict
	}
	if email != "" {
		if ownerID, exists := m.byEmail[email]; exists && ownerID != userID {
			return nil, ErrConflict
		}
	}

	u.GoogleSub = googleSub
	u.Email = email
	u.AuthProvider = ProviderLinkedGoogle
	u.UpdatedAt = time.Now().UTC()
	m.byGoogleSub[googleSub] = userID
	if email != "" {
		m.byEmail[email] = userID
	}
	return cloneUser(u), nil
}

func (m *MemoryStore) UpdateRefreshToken(_ context.Context, userID, refreshHash string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	u, ok := m.users[userID]
	if !ok {
		return ErrNotFound
	}
	now := time.Now().UTC()
	u.RefreshTokenHash = refreshHash
	u.LastLoginAt = now
	u.UpdatedAt = now
	return nil
}

func (m *MemoryStore) DeleteUserAccount(_ context.Context, userID string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	u, ok := m.users[userID]
	if !ok {
		return ErrNotFound
	}
	if u.GuestDeviceID != "" {
		delete(m.byGuestDev, u.GuestDeviceID)
	}
	if u.GoogleSub != "" {
		delete(m.byGoogleSub, u.GoogleSub)
	}
	if u.Email != "" {
		delete(m.byEmail, u.Email)
	}
	delete(m.users, userID)
	delete(m.profiles, userID)
	delete(m.currencies, userID)
	delete(m.ownedEquipment, userID)
	delete(m.inventory, userID)
	delete(m.recipes, userID)
	delete(m.catchesByUser, userID)
	delete(m.achievements, userID)
	delete(m.friends, userID)
	for _, fmap := range m.friends {
		delete(fmap, userID)
	}
	if cid, inClan := m.userClan[userID]; inClan {
		delete(m.userClan, userID)
		delete(m.userClanRole, userID)
		if cl, okC := m.clans[cid]; okC {
			cl.MemberCount--
			if cl.MemberCount <= 0 {
				delete(m.clans, cid)
			}
		}
	}
	delete(m.retentionStates, userID)
	delete(m.adTicketStates, userID)
	prefix := userID + ":"
	for k := range m.seasonPassClaims {
		if strings.HasPrefix(k, prefix) {
			delete(m.seasonPassClaims, k)
		}
	}
	return nil
}

func (m *MemoryStore) GetProfileAndCurrencies(ctx context.Context, userID string) (*PlayerProfile, *Currencies, error) {
	m = m.purchaseStore(ctx)
	m.mu.RLock()
	defer m.mu.RUnlock()
	p, okP := m.profiles[userID]
	c, okC := m.currencies[userID]
	if !okP || !okC {
		return nil, nil, ErrNotFound
	}
	return cloneProfile(p), cloneCurrencies(c), nil
}

func (m *MemoryStore) ApplyCurrencyMutation(ctx context.Context, mut CurrencyMutation) (*CurrencyTransaction, *Currencies, error) {
	m = m.purchaseStore(ctx)
	if mut.Delta == 0 {
		return nil, nil, ErrInvalidAmount
	}
	m.mu.Lock()
	defer m.mu.Unlock()

	if existingTx, exists := m.txByIdempKey[mut.IdempotencyKey]; exists {
		c := m.currencies[mut.UserID]
		replay := cloneTx(existingTx)
		replay.IdempotentReplay = true
		return replay, cloneCurrencies(c), nil
	}

	c, ok := m.currencies[mut.UserID]
	if !ok {
		return nil, nil, ErrNotFound
	}

	var balanceAfter int64
	switch mut.Currency {
	case CurrencyGold:
		if c.GoldBalance+mut.Delta < 0 {
			return nil, nil, ErrInsufficientFunds
		}
		c.GoldBalance += mut.Delta
		balanceAfter = c.GoldBalance
	case CurrencyDiamond:
		if c.DiamondBalance+mut.Delta < 0 {
			return nil, nil, ErrInsufficientFunds
		}
		c.DiamondBalance += mut.Delta
		balanceAfter = c.DiamondBalance
	case CurrencyTicket:
		next := int64(c.TicketBalance) + mut.Delta
		if next < 0 {
			return nil, nil, ErrInsufficientFunds
		}
		c.TicketBalance = int(next)
		balanceAfter = next
	default:
		return nil, nil, errors.New("unsupported currency type")
	}

	now := time.Now().UTC()
	c.Version++
	c.UpdatedAt = now

	var idBuf [16]byte
	_, _ = rand.Read(idBuf[:])
	tx := &CurrencyTransaction{
		ID:             hex.EncodeToString(idBuf[:]),
		UserID:         mut.UserID,
		IdempotencyKey: mut.IdempotencyKey,
		Currency:       mut.Currency,
		Delta:          mut.Delta,
		BalanceAfter:   balanceAfter,
		Reason:         mut.Reason,
		ReferenceType:  mut.ReferenceType,
		ReferenceID:    mut.ReferenceID,
		CreatedAt:      now,
	}
	m.txByIdempKey[mut.IdempotencyKey] = tx

	return cloneTx(tx), cloneCurrencies(c), nil
}

func (m *MemoryStore) RecordRoomStart(_ context.Context, rec RoomHistoryRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	cp := rec
	m.rooms[rec.RoomID] = &cp
	return nil
}

func (m *MemoryStore) RecordRoomEnd(_ context.Context, roomID string, peakPlayers int, endedAt time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if rec, ok := m.rooms[roomID]; ok {
		if peakPlayers > rec.PeakPlayers {
			rec.PeakPlayers = peakPlayers
		}
		t := endedAt
		rec.EndedAt = &t
	}
	return nil
}

func cloneUser(u *User) *User {
	if u == nil {
		return nil
	}
	cp := *u
	return &cp
}

func cloneProfile(p *PlayerProfile) *PlayerProfile {
	if p == nil {
		return nil
	}
	cp := *p
	return &cp
}

func cloneCurrencies(c *Currencies) *Currencies {
	if c == nil {
		return nil
	}
	cp := *c
	return &cp
}

func cloneTx(t *CurrencyTransaction) *CurrencyTransaction {
	if t == nil {
		return nil
	}
	cp := *t
	return &cp
}
