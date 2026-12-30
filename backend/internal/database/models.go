package database

import (
	"context"
	"errors"
	"time"
)

var (
	ErrNotFound          = errors.New("record not found")
	ErrConflict          = errors.New("record conflict")
	ErrInsufficientFunds = errors.New("insufficient currency balance")
	ErrInvalidAmount     = errors.New("currency delta cannot be zero")
	ErrAlreadyLinked     = errors.New("account already linked to google")
	ErrSuspended         = errors.New("user account is suspended")
)

type AuthProvider string

const (
	ProviderGuest        AuthProvider = "guest"
	ProviderGoogle       AuthProvider = "google"
	ProviderLinkedGoogle AuthProvider = "linked_google"
)

type CurrencyType string

const (
	CurrencyGold    CurrencyType = "gold"
	CurrencyDiamond CurrencyType = "diamond"
	CurrencyTicket  CurrencyType = "ticket"
)

type User struct {
	ID               string       `json:"id"`
	AuthProvider     AuthProvider `json:"auth_provider"`
	GuestDeviceID    string       `json:"guest_device_id,omitempty"`
	GuestSecretHash  string       `json:"-"`
	GoogleSub        string       `json:"google_sub,omitempty"`
	Email            string       `json:"email,omitempty"`
	RefreshTokenHash string       `json:"-"`
	IsSuspended      bool         `json:"is_suspended"`
	SuspensionReason string       `json:"suspension_reason,omitempty"`
	LastLoginAt      time.Time    `json:"last_login_at"`
	CreatedAt        time.Time    `json:"created_at"`
	UpdatedAt        time.Time    `json:"updated_at"`
}

type PlayerProfile struct {
	UserID            string     `json:"user_id"`
	DisplayName       string     `json:"display_name"`
	AvatarID          string     `json:"avatar_id"`
	CharacterSkin     string     `json:"character_skin"`
	HatCosmetic       string     `json:"hat_cosmetic"`
	StarlightCosmetic string     `json:"starlight_cosmetic,omitempty"`
	Gender            string     `json:"gender"`
	Hairstyle         string     `json:"hairstyle"`
	HairColor         string     `json:"hair_color"`
	SkinTone          string     `json:"skin_tone"`
	WearCap           bool       `json:"wear_cap"`
	Level             int        `json:"level"`
	XP                int64      `json:"xp"`
	VIPTier           int        `json:"vip_tier"`
	VIPExpiresAt      *time.Time `json:"vip_expires_at,omitempty"`
	TotalCatches      int        `json:"total_catches"`
	HeaviestCatchKg   float64    `json:"heaviest_catch_kg"`
	TournamentsWon    int        `json:"tournaments_won"`
	EquippedRodID     string     `json:"equipped_rod_id"`
	EquippedReelID    string     `json:"equipped_reel_id"`
	EquippedLineID    string     `json:"equipped_line_id"`
	EquippedHookID    string     `json:"equipped_hook_id"`
	EquippedBaitID    string     `json:"equipped_bait_id"`
	ClanTag           string     `json:"clan_tag,omitempty"`
	CreatedAt         time.Time  `json:"created_at"`
	UpdatedAt         time.Time  `json:"updated_at"`
}

// IsVIPActive returns true only when the player has a VIP tier and their expiry timestamp is still in the future.
func (p *PlayerProfile) IsVIPActive(now time.Time) bool {
	if p == nil || p.VIPTier <= 0 {
		return false
	}
	if p.VIPExpiresAt != nil && !p.VIPExpiresAt.After(now) {
		return false
	}
	return true
}

type Currencies struct {
	UserID         string    `json:"user_id"`
	GoldBalance    int64     `json:"gold_balance"`
	DiamondBalance int64     `json:"diamond_balance"`
	TicketBalance  int       `json:"ticket_balance"`
	Version        int64     `json:"version"`
	UpdatedAt      time.Time `json:"updated_at"`
}

type CurrencyMutation struct {
	UserID         string
	IdempotencyKey string
	Currency       CurrencyType
	Delta          int64
	Reason         string
	ReferenceType  string
	ReferenceID    string
}

type CurrencyTransaction struct {
	ID               string       `json:"id"`
	UserID           string       `json:"user_id"`
	IdempotencyKey   string       `json:"idempotency_key"`
	Currency         CurrencyType `json:"currency_type"`
	Delta            int64        `json:"delta"`
	BalanceAfter     int64        `json:"balance_after"`
	Reason           string       `json:"reason"`
	ReferenceType    string       `json:"reference_type,omitempty"`
	ReferenceID      string       `json:"reference_id,omitempty"`
	IdempotentReplay bool         `json:"idempotent_replay,omitempty"`
	CreatedAt        time.Time    `json:"created_at"`
}

type RoomHistoryRecord struct {
	RoomID           string     `json:"room_id"`
	PondID           string     `json:"pond_id"`
	RoomType         string     `json:"room_type"`
	OwnerUserID      string     `json:"owner_user_id,omitempty"`
	MaxPlayers       int        `json:"max_players"`
	PeakPlayers      int        `json:"peak_players"`
	WeatherCondition string     `json:"weather_condition"`
	WaterTurbidity   float64    `json:"water_turbidity"`
	StartedAt        time.Time  `json:"started_at"`
	EndedAt          *time.Time `json:"ended_at,omitempty"`
}

type RetentionStateRecord struct {
	UserID          string          `json:"user_id"`
	LastCheckInDate string          `json:"last_checkin_date"`
	StreakDay       int             `json:"streak_day"`
	QuestDate       string          `json:"quest_date"`
	CatchCount      int             `json:"catch_count"`
	CraftCount      int             `json:"craft_count"`
	HeavyCatchCount int             `json:"heavy_catch_count"`
	ClaimedQuests   map[string]bool `json:"claimed_quests"`
}

type AdTicketStateRecord struct {
	DoubleCatch, FreeRepair, DoubleDaily, EmergencyBait int
	UserID                                              string `json:"user_id"`
	UTCDate                                             string `json:"utc_date"`
	WatchedTowardNext                                   int    `json:"watched_toward_next"`
	TicketsEarnedToday                                  int    `json:"tickets_earned_today"`
}

type GlobalRankEntry struct {
	Rank            int     `json:"rank"`
	UserID          string  `json:"user_id"`
	DisplayName     string  `json:"display_name"`
	AvatarID        string  `json:"avatar_id"`
	ClanTag         string  `json:"clan_tag,omitempty"`
	Level           int     `json:"level"`
	XP              int64   `json:"xp"`
	TotalCatches    int     `json:"total_catches"`
	HeaviestCatchKg float64 `json:"heaviest_catch_kg"`
	TournamentsWon  int     `json:"tournaments_won"`
	RankTier        string  `json:"rank_tier"`
}

type SeasonPassClaim struct {
	UserID   string `json:"user_id"`
	SeasonID string `json:"season_id"`
	Tier     int    `json:"tier"`
	Track    string `json:"track"` // free | vip
}

type ClanWarEntry struct {
	Rank            int     `json:"rank"`
	ClanID          string  `json:"clan_id"`
	Tag             string  `json:"tag"`
	Name            string  `json:"name"`
	MemberCount     int     `json:"member_count"`
	WarPoints       int64   `json:"war_points"`
	TotalCatches    int     `json:"total_catches"`
	HeaviestCatchKg float64 `json:"heaviest_catch_kg"`
}

func ComputeSeasonRankTier(heaviestKg float64, totalCatches int, xp int64) string {
	switch {
	case heaviestKg >= 9.0 || totalCatches >= 35 || xp >= 3000:
		return "Raja Galatama"
	case heaviestKg >= 6.5 || totalCatches >= 18 || xp >= 1400:
		return "Master Empang"
	case heaviestKg >= 4.0 || totalCatches >= 6 || xp >= 450:
		return "Juragan"
	default:
		return "Pemula"
	}
}

// Store abstracts authoritative persistence so gameplay services remain transport- and DB-driver agnostic.
type Store interface {
	WithPurchase(ctx context.Context, userID string, apply func(context.Context) error) error
	ClaimAdCatch(ctx context.Context, userID, catch string) (bool, error)
	Mode() string
	Ping(ctx context.Context) error
	Close() error

	// Identity & Account Lifecycle
	CreateGuestUser(ctx context.Context, userID, deviceID, secretHash, displayName, refreshHash string) (*User, *PlayerProfile, *Currencies, error)
	GetUserByID(ctx context.Context, userID string) (*User, error)
	GetUserByGuestDevice(ctx context.Context, deviceID string) (*User, error)
	GetUserByGoogleSub(ctx context.Context, googleSub string) (*User, error)
	CreateOrLoginGoogleUser(ctx context.Context, newUserID, googleSub, email, displayName, refreshHash string) (*User, *PlayerProfile, *Currencies, error)
	LinkGuestToGoogle(ctx context.Context, userID, googleSub, email string) (*User, error)
	UpdateRefreshToken(ctx context.Context, userID, refreshHash string) error
	DeleteUserAccount(ctx context.Context, userID string) error

	// Profile & Economy
	GetProfileAndCurrencies(ctx context.Context, userID string) (*PlayerProfile, *Currencies, error)
	ApplyCurrencyMutation(ctx context.Context, mut CurrencyMutation) (*CurrencyTransaction, *Currencies, error)

	// Room History Audit
	RecordRoomStart(ctx context.Context, rec RoomHistoryRecord) error
	RecordRoomEnd(ctx context.Context, roomID string, peakPlayers int, endedAt time.Time) error

	// Equipment, Inventory & Galatama Bait Crafting (Phases 6-7)
	ListEquipmentCatalog(ctx context.Context) ([]EquipmentItem, error)
	ListOwnedEquipment(ctx context.Context, userID string) ([]OwnedEquipment, error)
	GrantEquipmentOwnership(ctx context.Context, userID, equipmentID, source string) error
	AdjustEquipmentDurability(ctx context.Context, userID, equipmentID string, delta int) (*OwnedEquipment, error)
	EquipGearItem(ctx context.Context, userID, equipmentID string) (*PlayerProfile, error)
	ListBaitIngredients(ctx context.Context) ([]BaitIngredient, error)
	ListPlayerInventory(ctx context.Context, userID string) ([]InventoryStack, error)
	AdjustInventoryItem(ctx context.Context, userID, itemType, itemID string, delta int, affinity map[string]float64) (*InventoryStack, error)
	SaveBaitRecipe(ctx context.Context, rec BaitRecipe) (*BaitRecipe, error)
	ListBaitRecipes(ctx context.Context, userID string) ([]BaitRecipe, error)
	EquipBait(ctx context.Context, userID, baitItemID string) (*PlayerProfile, error)
	SetVIPStatus(ctx context.Context, userID string, tier int, expiresAt time.Time) (*PlayerProfile, error)

	// Fishing Attempts, Landed Catches & Achievements (Phases 3-4)
	RecordFishingAttempt(ctx context.Context, attempt FishingAttempt) error
	RecordLandedCatch(ctx context.Context, attempt FishingAttempt, catch CatchRecord, rewardIdempKey string) (*CatchRecord, *PlayerProfile, *Currencies, []AchievementRecord, error)
	ListRecentCatches(ctx context.Context, userID string, limit int) ([]CatchRecord, error)
	ListAchievements(ctx context.Context, userID string) ([]AchievementRecord, error)

	// Tournaments (Phase 4)
	CreateTournamentRecord(ctx context.Context, t TournamentRecord) error
	RegisterTournamentEntry(ctx context.Context, tournamentID, userID string, station int, entryTxID string) error
	FinalizeTournamentResults(ctx context.Context, tournamentID string, results []TournamentResultRecord) error

	// Social: Friends, Blocks, Clans & Moderation Reports (Phase 5)
	UpsertFriendRelation(ctx context.Context, userID, targetUserID, status, initiatedBy string) error
	ListFriendRelations(ctx context.Context, userID string) ([]FriendRelationView, error)
	IsBlockedBetween(ctx context.Context, userA, userB string) (bool, error)
	CreateClan(ctx context.Context, clan ClanRecord) (*ClanRecord, error)
	JoinClan(ctx context.Context, clanID, userID string) (*ClanRecord, error)
	LeaveClan(ctx context.Context, userID string) error
	GetPlayerClan(ctx context.Context, userID string) (*ClanRecord, string, error)
	ListClans(ctx context.Context) ([]ClanRecord, error)
	RecordChatReport(ctx context.Context, rep ChatReportRecord) error

	// Purchases & Monetization Receipts (Phase 7)
	RecordVerifiedPurchase(ctx context.Context, p PurchaseRecord, grantMut *CurrencyMutation) (*PurchaseRecord, *Currencies, error)

	// Persistent Daily Retention, Ad Caps, Profile Customization & Global Leaderboard
	LoadRetentionState(ctx context.Context, userID string) (*RetentionStateRecord, error)
	SaveRetentionState(ctx context.Context, rec RetentionStateRecord) error
	LoadAdTicketState(ctx context.Context, userID string) (*AdTicketStateRecord, error)
	SaveAdTicketState(ctx context.Context, rec AdTicketStateRecord) error
	HasPurchaseOrder(ctx context.Context, externalOrderID string) (bool, error)
	UpdatePlayerProfileDisplay(ctx context.Context, userID, displayName, avatarID string) (*PlayerProfile, error)
	UpdateCharacterAppearance(ctx context.Context, userID, gender, hairstyle, hairColor, skinTone string, wearCap bool) (*PlayerProfile, error)
	ListGlobalLeaderboard(ctx context.Context, limit int) ([]GlobalRankEntry, error)
	ListPondBestCatches(ctx context.Context) ([]PondRecordRow, error)

	// Season Pass & Clan War (Live-Ops)
	ListSeasonPassClaims(ctx context.Context, userID, seasonID string) ([]SeasonPassClaim, error)
	RecordSeasonPassClaim(ctx context.Context, userID, seasonID string, tier int, track string) (bool, error)
	ListClanWarStandings(ctx context.Context, limit int) ([]ClanWarEntry, error)
}

// AtomicBaitCrafter executes ingredient deduction, prepared bait grant, and recipe persistence in a single atomic transaction (B04).
type AtomicBaitCrafter interface {
	CraftBaitAtomic(ctx context.Context, userID string, ingredients map[string]int, baitItemID string, batchQty int, affinity map[string]float64, rec BaitRecipe) (*InventoryStack, *BaitRecipe, error)
}

// TournamentPayoutOutboxItem represents a durable prize payout queued for idempotent delivery across crashes (B13).
type TournamentPayoutOutboxItem struct {
	IdempotencyKey string
	TournamentID   string
	UserID         string
	Currency       CurrencyType
	Delta          int64
}

// TournamentPayoutOutbox persists and drains pending tournament rewards durably (B13).
type TournamentPayoutOutbox interface {
	EnqueueTournamentPayouts(ctx context.Context, items []TournamentPayoutOutboxItem) error
	DrainPendingTournamentPayouts(ctx context.Context, limit int) (delivered int, remaining int, err error)
}

// AdminUserSummary is a safe read-only summary row for the Admin / Moderation Dashboard.
type AdminUserSummary struct {
	UserID           string    `json:"user_id"`
	DisplayName      string    `json:"display_name"`
	AuthProvider     string    `json:"auth_provider"`
	Level            int       `json:"level"`
	XP               int64     `json:"xp"`
	TotalCatches     int       `json:"total_catches"`
	HeaviestCatchKg  float64   `json:"heaviest_catch_kg"`
	IsSuspended      bool      `json:"is_suspended"`
	SuspensionReason string    `json:"suspension_reason,omitempty"`
	LastLoginAt      time.Time `json:"last_login_at"`
}

// ModerationStore provides admin moderation operations (ban/unban, player directory, chat report review).
type ModerationStore interface {
	SetUserSuspended(ctx context.Context, userID string, suspended bool, reason string) (*User, error)
	ListUsersSummary(ctx context.Context, limit int) ([]AdminUserSummary, error)
	ListChatReports(ctx context.Context, limit int) ([]ChatReportRecord, error)
	ResolveChatReport(ctx context.Context, reportID, status string) error
}

// BaitTradeRecord represents a direct bait gift or 2-way escrowed bait barter between friends/clanmates.
type BaitTradeRecord struct {
	ID              string     `json:"id"`
	FromUserID      string     `json:"from_user_id"`
	FromDisplayName string     `json:"from_display_name,omitempty"`
	ToUserID        string     `json:"to_user_id"`
	ToDisplayName   string     `json:"to_display_name,omitempty"`
	TradeType       string     `json:"trade_type"` // "gift" | "barter"
	OfferItemType   string     `json:"offer_item_type"`
	OfferItemID     string     `json:"offer_item_id"`
	OfferQty        int        `json:"offer_qty"`
	RequestItemType string     `json:"request_item_type,omitempty"`
	RequestItemID   string     `json:"request_item_id,omitempty"`
	RequestQty      int        `json:"request_qty,omitempty"`
	Status          string     `json:"status"` // "pending" | "completed" | "declined" | "cancelled"
	Note            string     `json:"note,omitempty"`
	CreatedAt       time.Time  `json:"created_at"`
	ResolvedAt      *time.Time `json:"resolved_at,omitempty"`
}

// BaitTradeStore handles atomic bait gifting and escrowed 2-way barter trades.
type BaitTradeStore interface {
	GiftBaitAtomic(ctx context.Context, fromUserID, toUserID, itemType, itemID string, qty int, note string) (*BaitTradeRecord, error)
	CreateBaitBarterAtomic(ctx context.Context, fromUserID, toUserID, offerType, offerID string, offerQty int, reqType, reqID string, reqQty int, note string) (*BaitTradeRecord, error)
	AcceptBaitBarterAtomic(ctx context.Context, tradeID, actingUserID string) (*BaitTradeRecord, error)
	DeclineBaitBarterAtomic(ctx context.Context, tradeID, actingUserID string) (*BaitTradeRecord, error)
	ListBaitTradesForUser(ctx context.Context, userID string, limit int) ([]BaitTradeRecord, error)
}
