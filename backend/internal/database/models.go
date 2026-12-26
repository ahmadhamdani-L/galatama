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
	UserID          string    `json:"user_id"`
	DisplayName     string    `json:"display_name"`
	AvatarID        string    `json:"avatar_id"`
	CharacterSkin   string    `json:"character_skin"`
	HatCosmetic     string    `json:"hat_cosmetic"`
	Level           int       `json:"level"`
	XP              int64     `json:"xp"`
	VIPTier         int        `json:"vip_tier"`
	VIPExpiresAt    *time.Time `json:"vip_expires_at,omitempty"`
	TotalCatches    int        `json:"total_catches"`
	HeaviestCatchKg float64    `json:"heaviest_catch_kg"`
	TournamentsWon  int        `json:"tournaments_won"`
	EquippedRodID   string     `json:"equipped_rod_id"`
	EquippedReelID  string     `json:"equipped_reel_id"`
	EquippedLineID  string     `json:"equipped_line_id"`
	EquippedHookID  string     `json:"equipped_hook_id"`
	EquippedBaitID  string     `json:"equipped_bait_id"`
	ClanTag         string     `json:"clan_tag,omitempty"`
	CreatedAt       time.Time `json:"created_at"`
	UpdatedAt       time.Time `json:"updated_at"`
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
	ID             string       `json:"id"`
	UserID         string       `json:"user_id"`
	IdempotencyKey string       `json:"idempotency_key"`
	Currency       CurrencyType `json:"currency_type"`
	Delta          int64        `json:"delta"`
	BalanceAfter   int64        `json:"balance_after"`
	Reason         string       `json:"reason"`
	ReferenceType  string       `json:"reference_type,omitempty"`
	ReferenceID    string       `json:"reference_id,omitempty"`
	CreatedAt      time.Time    `json:"created_at"`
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

// Store abstracts authoritative persistence so gameplay services remain transport- and DB-driver agnostic.
type Store interface {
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
}
