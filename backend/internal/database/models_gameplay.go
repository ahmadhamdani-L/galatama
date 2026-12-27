package database

import "time"

type EquipmentItem struct {
	ID             string            `json:"id"`
	Category       string            `json:"category"` // rod | reel | line | hook | float | cosmetic
	Name           string            `json:"name"`
	Rarity         string            `json:"rarity"`
	MinLevel       int               `json:"min_level"`
	GoldPrice      int64             `json:"gold_price"`
	DiamondPrice   int64             `json:"diamond_price"`
	MaxTensionKg   float64           `json:"max_tension_kg"`
	CastDistanceM  float64           `json:"cast_distance_m"`
	DragSmoothness float64           `json:"drag_smoothness"`
	DurabilityMax  int               `json:"durability_max"`
	Stats          map[string]string `json:"stats,omitempty"`
}

type OwnedEquipment struct {
	EquipmentID       string    `json:"equipment_id"`
	UserID            string    `json:"user_id"`
	DurabilityCurrent int       `json:"durability_current"`
	UpgradeLevel      int       `json:"upgrade_level"`
	AcquiredSource    string    `json:"acquired_source"`
	AcquiredAt        time.Time `json:"acquired_at"`
}

type BaitIngredient struct {
	ID              string             `json:"id"`
	Name            string             `json:"name"`
	IngredientType  string             `json:"ingredient_type"`
	GoldPrice       int64              `json:"gold_price"`
	SpeciesAffinity map[string]float64 `json:"species_affinity"`
}

type InventoryStack struct {
	UserID    string             `json:"user_id"`
	ItemType  string             `json:"item_type"` // bait_ingredient | prepared_bait | booster | ticket_voucher
	ItemID    string             `json:"item_id"`
	Quantity  int                `json:"quantity"`
	Affinity  map[string]float64 `json:"affinity,omitempty"`
	UpdatedAt time.Time          `json:"updated_at"`
}

type BaitRecipe struct {
	ID               string         `json:"id"`
	UserID           string         `json:"user_id"`
	BaitItemID       string         `json:"bait_item_id,omitempty"`
	RecipeName       string         `json:"recipe_name"`
	IngredientRatios map[string]int `json:"ingredients"` // ingredient_id -> count per batch
	TargetSpecies    string         `json:"target_species"`
	LiquidRatio      float64        `json:"liquid_ratio,omitempty"`
	KneadLevel       float64        `json:"knead_level,omitempty"`
	Firmness         float64        `json:"firmness,omitempty"`
	BaitSize         string         `json:"bait_size,omitempty"`
	TextureClass     string         `json:"texture_class,omitempty"`
	AromaLabel       string         `json:"aroma_label,omitempty"`
	QualityTier      string         `json:"quality_tier,omitempty"`
	TimesCrafted     int            `json:"times_crafted"`
	CreatedAt        time.Time      `json:"created_at"`
}

type FishingAttempt struct {
	EncounterID     string    `json:"encounter_id"`
	UserID          string    `json:"user_id"`
	RoomID          string    `json:"room_id"`
	PondID          string    `json:"pond_id"`
	StationNumber   int       `json:"station_number"`
	RodID           string    `json:"rod_id"`
	BaitItemID      string    `json:"bait_item_id"`
	Outcome         string    `json:"outcome"` // no_bite | missed_hook | line_snapped | hook_pulled | escaped | foul_hooked | landed
	HookLocation    string    `json:"hook_location,omitempty"`
	SpeciesID       string    `json:"species_id,omitempty"`
	WeightKg        float64   `json:"weight_kg,omitempty"`
	FightDurationMs int       `json:"fight_duration_ms"`
	CreatedAt       time.Time `json:"created_at"`
}

type CatchRecord struct {
	ID           string    `json:"id"`
	EncounterID  string    `json:"encounter_id"`
	UserID       string    `json:"user_id"`
	RoomID       string    `json:"room_id"`
	TournamentID string    `json:"tournament_id,omitempty"`
	PondID       string    `json:"pond_id"`
	SpeciesID    string    `json:"species_id"`
	SpeciesName  string    `json:"species_name"`
	Rarity       string    `json:"rarity"`
	WeightKg     float64   `json:"weight_kg"`
	LengthCm     float64   `json:"length_cm"`
	HookLocation string    `json:"hook_location,omitempty"`
	IsValidCatch bool      `json:"is_valid_catch"`
	IsTrophy     bool      `json:"is_trophy"`
	GoldAwarded  int64     `json:"gold_awarded"`
	XPAwarded    int       `json:"xp_awarded"`
	CaughtAt     time.Time `json:"caught_at"`
}

type AchievementRecord struct {
	AchievementCode string     `json:"achievement_code"`
	ProgressValue   int64      `json:"progress_value"`
	TargetValue     int64      `json:"target_value"`
	UnlockedAt      *time.Time `json:"unlocked_at,omitempty"`
}

type TournamentRecord struct {
	ID              string    `json:"id"`
	RoomID          string    `json:"room_id"`
	PondID          string    `json:"pond_id"`
	Title           string    `json:"title"`
	RankingMode     string    `json:"ranking_mode"`
	EntryTicketCost int       `json:"entry_ticket_cost"`
	EntryGoldCost   int64     `json:"entry_gold_cost"`
	MaxParticipants int       `json:"max_participants"`
	DurationSeconds int       `json:"duration_seconds"`
	Status          string    `json:"status"`
	StartsAt        time.Time `json:"starts_at"`
	EndsAt          time.Time `json:"ends_at"`
}

type TournamentResultRecord struct {
	TournamentID     string  `json:"tournament_id"`
	UserID           string  `json:"user_id"`
	DisplayName      string  `json:"display_name,omitempty"`
	FinalRank        int     `json:"final_rank"`
	BestFishKg       float64 `json:"best_fish_kg"`
	TotalWeightKg    float64 `json:"total_weight_kg"`
	TotalCatchCount  int     `json:"total_catch_count"`
	TournamentPoints int     `json:"tournament_points"`
	RewardGold       int64   `json:"reward_gold"`
	RewardTickets    int     `json:"reward_tickets"`
}

type FriendRelationView struct {
	FriendUserID string    `json:"friend_user_id"`
	DisplayName  string    `json:"display_name"`
	Status       string    `json:"status"` // pending | accepted | blocked
	InitiatedBy  string    `json:"initiated_by"`
	UpdatedAt    time.Time `json:"updated_at"`
}

type ClanRecord struct {
	ID              string    `json:"id"`
	Tag             string    `json:"tag"`
	Name            string    `json:"name"`
	Description     string    `json:"description"`
	EmblemID        string    `json:"emblem_id"`
	LeaderUserID    string    `json:"leader_user_id"`
	MemberCount     int       `json:"member_count"`
	TotalClanPoints int64     `json:"total_clan_points"`
	CreatedAt       time.Time `json:"created_at"`
}

type ChatReportRecord struct {
	ReporterUserID string    `json:"reporter_user_id"`
	ReportedUserID string    `json:"reported_user_id"`
	RoomID         string    `json:"room_id"`
	MessageExcerpt string    `json:"message_excerpt"`
	Reason         string    `json:"reason"`
	CreatedAt      time.Time `json:"created_at"`
}

type PurchaseRecord struct {
	ID                string    `json:"id"`
	UserID            string    `json:"user_id"`
	StoreProvider     string    `json:"store_provider"` // google_play | internal_shop | admob_ssv
	ProductSKU        string    `json:"product_sku"`
	ExternalOrderID   string    `json:"external_order_id"`
	PurchaseTokenHash string    `json:"-"`
	AmountMinorUnits  int64     `json:"amount_minor_units"`
	CurrencyCode      string    `json:"currency_code"`
	Status            string    `json:"status"`
	GrantTxID         string    `json:"grant_tx_id,omitempty"`
	CreatedAt         time.Time `json:"created_at"`
}

// PondRecordRow holds the heaviest valid mouth-hooked catch per pond from persistent storage.
type PondRecordRow struct {
	PondID      string
	HolderName  string
	SpeciesName string
	WeightKg    float64
	StationID   int
	UpdatedUnix int64
}

// DefaultEquipmentCatalog returns the canonical server-side equipment & cosmetic definitions (multi-tier progression).
func DefaultEquipmentCatalog() []EquipmentItem {
	return []EquipmentItem{
		// 7-Tier Galatama Rods (Pemula -> Harian -> Subang Carbon -> Bogor Graphite -> Titan Babon -> Toray Monster -> Raja Galatama)
		{ID: "rod_bamboo_starter", Category: "rod", Name: "Joran Galatama Pemula 180cm", Rarity: "common", MinLevel: 1, GoldPrice: 0, MaxTensionKg: 6.5, CastDistanceM: 20.0, DragSmoothness: 0.72, DurabilityMax: 100},
		{ID: "rod_fiber_harian", Category: "rod", Name: "Joran Fiber Harian 195cm", Rarity: "uncommon", MinLevel: 1, GoldPrice: 220, MaxTensionKg: 9.0, CastDistanceM: 22.0, DragSmoothness: 0.78, DurabilityMax: 125},
		{ID: "rod_carbon_subang", Category: "rod", Name: "Joran Carbon Subang Pro 210cm", Rarity: "rare", MinLevel: 2, GoldPrice: 450, MaxTensionKg: 11.5, CastDistanceM: 25.0, DragSmoothness: 0.84, DurabilityMax: 150},
		{ID: "rod_graphite_bogor", Category: "rod", Name: "Joran Graphite Telaga Bogor 225cm", Rarity: "epic", MinLevel: 3, GoldPrice: 880, MaxTensionKg: 14.5, CastDistanceM: 26.5, DragSmoothness: 0.89, DurabilityMax: 190},
		{ID: "rod_titan_babon", Category: "rod", Name: "Joran Titan Master Babon 240cm", Rarity: "legendary", MinLevel: 4, GoldPrice: 1500, DiamondPrice: 40, MaxTensionKg: 17.5, CastDistanceM: 28.0, DragSmoothness: 0.94, DurabilityMax: 250},
		{ID: "rod_toray_monster", Category: "rod", Name: "Joran Karbon Toray Monster 255cm", Rarity: "legendary", MinLevel: 6, GoldPrice: 2600, DiamondPrice: 75, MaxTensionKg: 21.5, CastDistanceM: 29.0, DragSmoothness: 0.96, DurabilityMax: 320},
		{ID: "rod_raja_galatama", Category: "rod", Name: "Joran Raja Empang Nusantara 270cm", Rarity: "legendary", MinLevel: 8, GoldPrice: 4200, DiamondPrice: 120, MaxTensionKg: 25.0, CastDistanceM: 30.0, DragSmoothness: 0.98, DurabilityMax: 400},
		// 6-Tier Spinning Reels
		{ID: "reel_spin_1000", Category: "reel", Name: "Reel Putar Seri 1000", Rarity: "common", MinLevel: 1, GoldPrice: 0, MaxTensionKg: 6.0, CastDistanceM: 20.0, DragSmoothness: 0.75, DurabilityMax: 100},
		{ID: "reel_empang_2000", Category: "reel", Name: "Reel Empang Smooth 2000", Rarity: "uncommon", MinLevel: 1, GoldPrice: 200, MaxTensionKg: 9.2, CastDistanceM: 22.0, DragSmoothness: 0.82, DurabilityMax: 125},
		{ID: "reel_baitcast_3000", Category: "reel", Name: "Reel Galatama Precision 3000", Rarity: "rare", MinLevel: 2, GoldPrice: 400, MaxTensionKg: 12.0, CastDistanceM: 24.0, DragSmoothness: 0.88, DurabilityMax: 150},
		{ID: "reel_dragmaster_4000", Category: "reel", Name: "Reel DragMaster Carbon 4000", Rarity: "epic", MinLevel: 3, GoldPrice: 820, MaxTensionKg: 15.0, CastDistanceM: 25.5, DragSmoothness: 0.92, DurabilityMax: 195},
		{ID: "reel_tournament_5000", Category: "reel", Name: "Reel Master Tournament 5000", Rarity: "legendary", MinLevel: 4, GoldPrice: 1400, DiamondPrice: 35, MaxTensionKg: 18.0, CastDistanceM: 27.0, DragSmoothness: 0.96, DurabilityMax: 250},
		{ID: "reel_monster_6000", Category: "reel", Name: "Reel Monster Drag 6000 Pro", Rarity: "legendary", MinLevel: 7, GoldPrice: 3200, DiamondPrice: 95, MaxTensionKg: 24.0, CastDistanceM: 29.0, DragSmoothness: 0.98, DurabilityMax: 360},
		// 6-Tier Fishing Lines (including Wire Neklin Leader immune to Bawal razor teeth!)
		{ID: "line_mono_6lb", Category: "line", Name: "Senar Monofilament 6lb", Rarity: "common", MinLevel: 1, GoldPrice: 0, MaxTensionKg: 5.8, CastDistanceM: 20.0, DragSmoothness: 0.78, DurabilityMax: 100},
		{ID: "line_mono_12lb", Category: "line", Name: "Senar Monofilament Lentur 12lb", Rarity: "uncommon", MinLevel: 1, GoldPrice: 160, MaxTensionKg: 8.8, CastDistanceM: 21.5, DragSmoothness: 0.82, DurabilityMax: 120},
		{ID: "line_pe2_braid", Category: "line", Name: "Senar Braided PE 2.0 Anti-Putus", Rarity: "rare", MinLevel: 2, GoldPrice: 300, MaxTensionKg: 11.8, CastDistanceM: 24.0, DragSmoothness: 0.86, DurabilityMax: 140},
		{ID: "line_neklin_bawal", Category: "line", Name: "Seling Neklin Anti-Gigi Bawal 14.5kg", Rarity: "epic", MinLevel: 2, GoldPrice: 540, MaxTensionKg: 14.5, CastDistanceM: 23.0, DragSmoothness: 0.89, DurabilityMax: 175, Stats: map[string]string{"anti_bawal_teeth": "true"}},
		{ID: "line_fluorocarbon_pro", Category: "line", Name: "Senar Fluorocarbon Babon 30lb", Rarity: "epic", MinLevel: 3, GoldPrice: 900, DiamondPrice: 20, MaxTensionKg: 17.0, CastDistanceM: 26.0, DragSmoothness: 0.93, DurabilityMax: 200},
		{ID: "line_pe5_monster", Category: "line", Name: "Senar Braided PE 5.0 Monster 50lb", Rarity: "legendary", MinLevel: 6, GoldPrice: 2200, DiamondPrice: 60, MaxTensionKg: 24.0, CastDistanceM: 28.0, DragSmoothness: 0.96, DurabilityMax: 300},
		// 6-Tier Hooks (including Barbless Galatama & Illegal hooks for rule enforcement)
		{ID: "hook_carbon_s6", Category: "hook", Name: "Kail Tunggal Barbless #6 (Sah Galatama)", Rarity: "common", MinLevel: 1, GoldPrice: 0, MaxTensionKg: 7.0, CastDistanceM: 20.0, DragSmoothness: 0.80, DurabilityMax: 100, Stats: map[string]string{"hook_type": "single_barbless", "hook_size": "6", "barbless": "true", "max_hooks": "1"}},
		{ID: "hook_carbon_s4", Category: "hook", Name: "Kail Baja Barbless Harian #4", Rarity: "uncommon", MinLevel: 1, GoldPrice: 130, MaxTensionKg: 10.5, CastDistanceM: 21.0, DragSmoothness: 0.86, DurabilityMax: 130, Stats: map[string]string{"hook_type": "single_barbless", "hook_size": "4", "barbless": "true", "max_hooks": "1"}},
		{ID: "hook_owner_babon", Category: "hook", Name: "Kail Baja Barbless Indukan #2", Rarity: "rare", MinLevel: 2, GoldPrice: 250, MaxTensionKg: 14.5, CastDistanceM: 22.0, DragSmoothness: 0.91, DurabilityMax: 160, Stats: map[string]string{"hook_type": "single_barbless", "hook_size": "2", "barbless": "true", "max_hooks": "1"}},
		{ID: "hook_monster_s1", Category: "hook", Name: "Kail Forged Barbless Monster #1", Rarity: "epic", MinLevel: 4, GoldPrice: 680, MaxTensionKg: 24.0, CastDistanceM: 23.0, DragSmoothness: 0.95, DurabilityMax: 240, Stats: map[string]string{"hook_type": "single_barbless", "hook_size": "1", "barbless": "true", "max_hooks": "1"}},
		{ID: "hook_rangkaian_ganda", Category: "hook", Name: "Rangkaian 2 Kail Ganda #4 (Khusus Harian)", Rarity: "uncommon", MinLevel: 1, GoldPrice: 120, MaxTensionKg: 10.5, CastDistanceM: 20.0, DragSmoothness: 0.85, DurabilityMax: 130, Stats: map[string]string{"hook_type": "double_rig", "hook_size": "4", "barbless": "true", "max_hooks": "2"}},
		{ID: "hook_garong_barbed", Category: "hook", Name: "Kail Garong Treble Beruit #1 (Ilegal Galatama)", Rarity: "common", MinLevel: 1, GoldPrice: 80, MaxTensionKg: 16.0, CastDistanceM: 18.0, DragSmoothness: 0.70, DurabilityMax: 120, Stats: map[string]string{"hook_type": "treble_barbed", "hook_size": "1", "barbless": "false", "max_hooks": "3"}},
		{ID: "skin_angler_jacket_blue", Category: "cosmetic", Name: "Jaket Pemancing Biru Standar", Rarity: "common", MinLevel: 1, GoldPrice: 0, DurabilityMax: 100, Stats: map[string]string{"slot": "skin", "skin_id": "angler_jacket_blue"}},
		{ID: "skin_angler_batik_gold", Category: "cosmetic", Name: "Rompi Batik Juara Galatama", Rarity: "epic", MinLevel: 1, GoldPrice: 800, DiamondPrice: 25, DurabilityMax: 100, Stats: map[string]string{"slot": "skin", "skin_id": "angler_batik_gold"}},
		{ID: "skin_jersey_merah_putih", Category: "cosmetic", Name: "Jersey Garuda Merah Putih", Rarity: "rare", MinLevel: 1, GoldPrice: 650, DiamondPrice: 18, DurabilityMax: 100, Stats: map[string]string{"slot": "skin", "skin_id": "jersey_merah_putih"}},
		{ID: "skin_hoodie_malam_neon", Category: "cosmetic", Name: "Hoodie Galatama Malam Neon", Rarity: "epic", MinLevel: 2, GoldPrice: 1100, DiamondPrice: 32, DurabilityMax: 100, Stats: map[string]string{"slot": "skin", "skin_id": "hoodie_malam_neon"}},
		{ID: "skin_kemeja_jawara_sunda", Category: "cosmetic", Name: "Kemeja Pangsi Jawara Sunda", Rarity: "epic", MinLevel: 2, GoldPrice: 950, DiamondPrice: 28, DurabilityMax: 100, Stats: map[string]string{"slot": "skin", "skin_id": "kemeja_jawara_sunda"}},
		{ID: "hat_cap_galatama", Category: "cosmetic", Name: "Topi Galatama Klasik", Rarity: "common", MinLevel: 1, GoldPrice: 0, DurabilityMax: 100, Stats: map[string]string{"slot": "hat", "hat_id": "cap_galatama"}},
		{ID: "hat_caping_sunda", Category: "cosmetic", Name: "Caping Bambu Nusantara", Rarity: "rare", MinLevel: 1, GoldPrice: 350, DiamondPrice: 10, DurabilityMax: 100, Stats: map[string]string{"slot": "hat", "hat_id": "caping_sunda"}},
		{ID: "hat_bucket_empang", Category: "cosmetic", Name: "Topi Bucket Anti-Panas Empang", Rarity: "uncommon", MinLevel: 1, GoldPrice: 320, DiamondPrice: 8, DurabilityMax: 100, Stats: map[string]string{"slot": "hat", "hat_id": "bucket_empang"}},
		{ID: "hat_kacamata_pro", Category: "cosmetic", Name: "Topi & Kacamata Polarized Pro", Rarity: "rare", MinLevel: 1, GoldPrice: 480, DiamondPrice: 14, DurabilityMax: 100, Stats: map[string]string{"slot": "hat", "hat_id": "kacamata_pro"}},
		{ID: "hat_peci_jawara", Category: "cosmetic", Name: "Peci Hitam Jawara Betawi", Rarity: "epic", MinLevel: 2, GoldPrice: 550, DiamondPrice: 16, DurabilityMax: 100, Stats: map[string]string{"slot": "hat", "hat_id": "peci_jawara"}},
		{ID: "cosmetic_starlight_cyan", Category: "cosmetic", Name: "Starlight Pelampung Neon Cyan", Rarity: "rare", MinLevel: 1, GoldPrice: 420, DiamondPrice: 12, DurabilityMax: 100, Stats: map[string]string{"slot": "starlight", "starlight_id": "starlight_cyan"}},
		{ID: "cosmetic_starlight_gold", Category: "cosmetic", Name: "Starlight Pelampung Emas Juara", Rarity: "epic", MinLevel: 2, GoldPrice: 900, DiamondPrice: 25, DurabilityMax: 100, Stats: map[string]string{"slot": "starlight", "starlight_id": "starlight_gold"}},
	}
}

// DefaultBaitIngredients returns the canonical Indonesian Galatama bait crafting ingredients
// with realistic species preferences (values > 1.0 attract, values < 1.0 deter wrong species).
func DefaultBaitIngredients() []BaitIngredient {
	return []BaitIngredient{
		{ID: "ing_pelet_halus", Name: "Pelet", IngredientType: "base_pellet", GoldPrice: 50, SpeciesAffinity: map[string]float64{"lele_master": 1.16, "ikan_mas": 1.15, "patin": 1.12, "bawal": 1.12}},
		{ID: "ing_tepung_pengikat", Name: "Tepung", IngredientType: "binder_flour", GoldPrice: 30, SpeciesAffinity: map[string]float64{"ikan_mas": 1.06, "ikan_mas_babon": 1.08, "lele_master": 1.04, "bawal": 1.06, "patin": 1.06}},
		{ID: "ing_essen_lele", Name: "Essen Lele", IngredientType: "essence_aroma", GoldPrice: 80, SpeciesAffinity: map[string]float64{"lele_master": 1.42, "bawal": 1.20, "patin": 1.12, "ikan_mas": 0.72, "ikan_mas_babon": 0.76}},
		{ID: "ing_kroto_kristal", Name: "Kroto", IngredientType: "protein_booster", GoldPrice: 60, SpeciesAffinity: map[string]float64{"ikan_mas_babon": 1.40, "ikan_mas": 1.32, "bawal": 1.08, "lele_master": 0.85}},
		{ID: "ing_jagung_manis", Name: "Jagung", IngredientType: "grain_sweet", GoldPrice: 40, SpeciesAffinity: map[string]float64{"ikan_mas_babon": 1.28, "ikan_mas": 1.24, "bawal": 1.22, "patin": 1.18, "lele_master": 0.68}},
		{ID: "ing_vanili_wangi", Name: "Vanili", IngredientType: "sweet_aroma", GoldPrice: 40, SpeciesAffinity: map[string]float64{"ikan_mas_babon": 1.26, "ikan_mas": 1.22, "patin": 1.28, "bawal": 1.16, "lele_master": 0.62}},
		// Authentic Indonesian Galatama species-specialist ingredients
		{ID: "ing_cacing_kalung", Name: "Cacing / Hati", IngredientType: "meat_protein", GoldPrice: 70, SpeciesAffinity: map[string]float64{"lele_master": 1.50, "bawal": 1.26, "patin": 1.05, "ikan_mas": 0.56, "ikan_mas_babon": 0.58}},
		{ID: "ing_tuna_deho", Name: "Tuna Deho", IngredientType: "fish_protein", GoldPrice: 85, SpeciesAffinity: map[string]float64{"ikan_mas_babon": 1.46, "ikan_mas": 1.38, "lele_master": 1.24, "bawal": 1.18, "patin": 1.12}},
		{ID: "ing_kacang_mede", Name: "Kacang Mede", IngredientType: "nut_aroma", GoldPrice: 65, SpeciesAffinity: map[string]float64{"bawal": 1.48, "patin": 1.22, "ikan_mas": 1.10, "lele_master": 0.66}},
		{ID: "ing_roti_santan", Name: "Roti Santan", IngredientType: "creamy_base", GoldPrice: 55, SpeciesAffinity: map[string]float64{"patin": 1.50, "ikan_mas": 1.22, "ikan_mas_babon": 1.20, "bawal": 1.14, "lele_master": 0.64}},
		// Legacy / advanced specialty ingredients preserved for full compatibility
		{ID: "ing_pelet_super", Name: "Pelet Super Indukan", IngredientType: "base_pellet", GoldPrice: 75, SpeciesAffinity: map[string]float64{"ikan_mas_babon": 1.28, "bawal": 1.18, "lele_master": 1.24, "patin": 1.18}},
		{ID: "ing_essen_pandan", Name: "Essen Pandan Wangi", IngredientType: "essence_aroma", GoldPrice: 60, SpeciesAffinity: map[string]float64{"ikan_mas_babon": 1.36, "ikan_mas": 1.28, "patin": 1.32, "lele_master": 0.68}},
		{ID: "ing_essen_tenggiri", Name: "Essen Tenggiri Amis", IngredientType: "essence_aroma", GoldPrice: 65, SpeciesAffinity: map[string]float64{"lele_master": 1.40, "bawal": 1.26, "ikan_mas": 0.74}},
		{ID: "ing_attractant_raja", Name: "Attractant Raja Empang", IngredientType: "secret_attractant", GoldPrice: 150, SpeciesAffinity: map[string]float64{"ikan_mas_babon": 1.45, "patin": 1.40, "lele_master": 1.38, "bawal": 1.35}},
	}
}

// LevelForXP computes angler progression level deterministically on the server.
func LevelForXP(xp int64) int {
	if xp <= 0 {
		return 1
	}
	lvl := 1 + int(xp/350)
	if lvl > 99 {
		return 99
	}
	return lvl
}
