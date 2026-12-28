package inventory

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"math"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"

	"galatama/backend/internal/database"
)

var (
	ErrEmptyRecipe       = errors.New("recipe must contain between 2 and 8 total ingredient units")
	ErrInvalidRecipeName = errors.New("recipe name must be 3-32 valid characters")
	ErrUnknownIngredient = errors.New("unknown bait ingredient id")
	slugRe               = regexp.MustCompile(`[^a-z0-9]+`)
)

// CraftParams holds detailed Indonesian Galatama bait preparation parameters from Scene A (Racik Umpan).
type CraftParams struct {
	RecipeName    string         `json:"recipe_name"`
	Ingredients   map[string]int `json:"ingredients"`
	LiquidRatio   float64        `json:"liquid_ratio"` // 0.10 (dry) .. 0.95 (wet); default 0.50
	KneadLevel    float64        `json:"knead_level"`  // 0.10 (loose) .. 0.95 (heavily kneaded); default 0.55
	BaitSize      string         `json:"bait_size"`    // "small" | "medium" | "large"
	TargetSpecies string         `json:"target_species"`
	SaveRecipe    bool           `json:"save_recipe"`
}

// BaitPhysicsProfile describes server-evaluated physical & chemical bait qualities affecting fish feeding and hook setting.
type BaitPhysicsProfile struct {
	TextureClass      string             `json:"texture_class"` // soft_dough | firm_dough | pellet_texture | grain_texture | sticky_bait | crumbly_bait
	TextureLabel      string             `json:"texture_label"`
	AromaLabel        string             `json:"aroma_label"`
	BindingLabel      string             `json:"binding_label"`
	AttractionLabel   string             `json:"attraction_label"`
	TargetDisplay     string             `json:"target_display"`
	QualityTier       string             `json:"quality_tier"` // poor | average | good | specialized
	LiquidRatio       float64            `json:"liquid_ratio"`
	Firmness          float64            `json:"firmness"`
	Stickiness        float64            `json:"stickiness"`
	WaterStabilitySec float64            `json:"water_stability_sec"`
	HookExposure      float64            `json:"hook_exposure"`
	RejectionChance   float64            `json:"rejection_chance"`
	BaitWeightRatio   float64            `json:"bait_weight_ratio"`
	DislikedSpecies   []string           `json:"disliked_species,omitempty"`
	RecipeAdvice      string             `json:"recipe_advice,omitempty"`
	IngredientIDs     []string           `json:"ingredient_ids"`
	SpeciesAffinity   map[string]float64 `json:"species_affinity"`
}

type FullInventoryView struct {
	OwnedEquipment []database.OwnedEquipment `json:"owned_equipment"`
	Items          []database.InventoryStack `json:"items"`
	Recipes        []database.BaitRecipe     `json:"recipes"`
}

type Service struct {
	store           database.Store
	mu              sync.RWMutex
	craftedProfiles map[string]BaitPhysicsProfile
}

func NewService(store database.Store) *Service {
	return &Service{
		store:           store,
		craftedProfiles: make(map[string]BaitPhysicsProfile),
	}
}

func (s *Service) GetPlayerInventoryView(ctx context.Context, userID string) (*FullInventoryView, error) {
	eq, err := s.store.ListOwnedEquipment(ctx, userID)
	if err != nil {
		return nil, err
	}
	items, err := s.store.ListPlayerInventory(ctx, userID)
	if err != nil {
		return nil, err
	}
	recipes, err := s.store.ListBaitRecipes(ctx, userID)
	if err != nil {
		return nil, err
	}
	return &FullInventoryView{
		OwnedEquipment: eq,
		Items:          items,
		Recipes:        recipes,
	}, nil
}

func (s *Service) EquipGear(ctx context.Context, userID, equipmentID string) (*database.PlayerProfile, error) {
	return s.store.EquipGearItem(ctx, userID, strings.TrimSpace(equipmentID))
}

func (s *Service) EquipBait(ctx context.Context, userID, baitItemID string) (*database.PlayerProfile, error) {
	return s.store.EquipBait(ctx, userID, strings.TrimSpace(baitItemID))
}

// DefaultStarterBaitProfile returns the baseline standard pellet profile.
func DefaultStarterBaitProfile() BaitPhysicsProfile {
	return BaitPhysicsProfile{
		TextureClass:      "pellet_texture",
		TextureLabel:      "Butiran Pelet",
		AromaLabel:        "Gurih Standar",
		BindingLabel:      "Cukup",
		AttractionLabel:   "Sedang",
		TargetDisplay:     "Lele, Ikan Mas, Bawal",
		QualityTier:       "average",
		LiquidRatio:       0.48,
		Firmness:          0.54,
		Stickiness:        0.50,
		WaterStabilitySec: 48.0,
		HookExposure:      0.68,
		RejectionChance:   0.22,
		BaitWeightRatio:   1.00,
		IngredientIDs:     []string{"ing_pelet_halus"},
		SpeciesAffinity:   map[string]float64{"lele_master": 1.08, "ikan_mas": 1.05, "bawal": 1.05},
	}
}

// EvaluateBaitRecipe deterministically computes texture, aroma, firmness, water stability, hook exposure, and fish response.
func EvaluateBaitRecipe(catalog []database.BaitIngredient, ingredients map[string]int, liquidRatio, kneadLevel float64, baitSize string) (BaitPhysicsProfile, error) {
	if liquidRatio <= 0.01 {
		liquidRatio = 0.50
	}
	if kneadLevel <= 0.01 {
		kneadLevel = 0.55
	}
	liquidRatio = clampF(liquidRatio, 0.10, 0.95)
	kneadLevel = clampF(kneadLevel, 0.10, 0.95)
	if baitSize == "" {
		baitSize = "medium"
	}

	byID := make(map[string]database.BaitIngredient, len(catalog))
	for _, ing := range catalog {
		byID[ing.ID] = ing
	}

	var pelletU, binderU, essenceU, grainU, proteinU, sweetU, meatU, fishProtU, nutU, creamyU, totalU int
	ingIDs := make([]string, 0, len(ingredients))
	allSpecies := []string{"lele_master", "ikan_mas", "ikan_mas_babon", "bawal", "patin"}
	blendedAffinity := make(map[string]float64, len(allSpecies))
	for _, sp := range allSpecies {
		blendedAffinity[sp] = 1.0
	}

	for ingID, qty := range ingredients {
		if qty < 0 {
			return BaitPhysicsProfile{}, ErrEmptyRecipe
		}
		if qty == 0 {
			continue
		}
		def, ok := byID[ingID]
		if !ok {
			return BaitPhysicsProfile{}, ErrUnknownIngredient
		}
		totalU += qty
		ingIDs = append(ingIDs, ingID)

		switch def.IngredientType {
		case "base_pellet":
			pelletU += qty
		case "binder_flour":
			binderU += qty
		case "essence_aroma", "secret_attractant":
			essenceU += qty
		case "grain_sweet":
			grainU += qty
			sweetU += qty
		case "sweet_aroma":
			sweetU += qty
		case "protein_booster":
			proteinU += qty
			grainU += qty
		case "meat_protein":
			meatU += qty
			proteinU += qty
		case "fish_protein":
			fishProtU += qty
			proteinU += qty
		case "nut_aroma":
			nutU += qty
			grainU += qty
		case "creamy_base":
			creamyU += qty
			sweetU += qty
		}

		for sp, mult := range def.SpeciesAffinity {
			cur := blendedAffinity[sp]
			if cur == 0 {
				cur = 1.0
			}
			// Positive affinity boosts attraction; values < 1.0 realistically deter incompatible species!
			if mult >= 1.0 {
				bonus := (mult - 1.0) * (0.52 * float64(qty))
				blendedAffinity[sp] = math.Min(1.68, round2(cur+bonus))
			} else {
				penalty := (1.0 - mult) * (0.48 * float64(qty))
				blendedAffinity[sp] = math.Max(0.20, round2(cur-penalty))
			}
		}
	}
	sort.Strings(ingIDs)

	if totalU < 2 || totalU > 8 {
		return BaitPhysicsProfile{}, ErrEmptyRecipe
	}

	baseSolid := pelletU + binderU + grainU + meatU + fishProtU + creamyU
	binderRatio := float64(binderU+creamyU) / float64(totalU)
	pelletRatio := float64(pelletU) / float64(totalU)
	grainRatio := float64(grainU) / float64(totalU)

	// Physical Stickiness & Firmness from flour/creamy binder, water balance, and hand-kneading
	stickiness := clampF(0.26+binderRatio*0.82+liquidRatio*0.32-grainRatio*0.18, 0.12, 0.98)
	waterDev := math.Abs(liquidRatio - 0.48)
	firmness := clampF(0.32+kneadLevel*0.42+binderRatio*0.34-(liquidRatio-0.48)*0.48, 0.12, 0.96)

	// Classify into the 6 distinct Galatama bait material textures
	texClass := "soft_dough"
	texLabel := "Lembut"
	switch {
	case liquidRatio < 0.26 || baseSolid == 0 || (binderU == 0 && creamyU == 0 && meatU == 0 && liquidRatio < 0.36):
		texClass = "crumbly_bait"
		texLabel = "Remah Mudah Hancur"
		firmness = math.Min(firmness, 0.28)
		stickiness = math.Min(stickiness, 0.26)
	case liquidRatio > 0.74 || (stickiness > 0.78 && liquidRatio > 0.60):
		texClass = "sticky_bait"
		texLabel = "Lengket Liat"
	case grainRatio >= 0.42 && binderU == 0:
		texClass = "grain_texture"
		texLabel = "Bulir Kasar"
	case pelletRatio >= 0.58 && binderU == 0 && kneadLevel < 0.52:
		texClass = "pellet_texture"
		texLabel = "Butiran Pelet"
	case firmness >= 0.68:
		texClass = "firm_dough"
		texLabel = "Kalis Padat"
	default:
		texClass = "soft_dough"
		texLabel = "Lembut"
	}

	// Aroma Profile & Chemical Overdose / Flavor Conflict Check
	aromaLabel := "Gurih Standar"
	overdosed := essenceU >= 4 || (baseSolid == 0 && essenceU >= 2)
	plainFlourOnly := binderU == totalU
	amisPower := meatU + fishProtU + essenceU
	switch {
	case overdosed:
		aromaLabel = "Overdosis Essen (Terlalu Menyengat)"
	case plainFlourOnly:
		aromaLabel = "Hambar Tepung Polos"
	case nutU > 0 && amisPower == 0:
		aromaLabel = "Gurih Kacang Mede"
	case creamyU > 0 && sweetU > 0 && meatU == 0:
		aromaLabel = "Santan Wangi Lembut"
	case meatU > 0 && sweetU == 0:
		aromaLabel = "Amis Daging Tajam"
	case fishProtU > 0 && (sweetU > 0 || pelletU > 0):
		aromaLabel = "Gurih Deho Wangi"
	case (pelletU > 0 || essenceU > 0) && sweetU > 0:
		aromaLabel = "Gurih Manis"
	case essenceU > 0 && sweetU == 0:
		aromaLabel = "Amis Gurih Tajam"
	case sweetU > 0 && essenceU == 0 && pelletU == 0 && fishProtU == 0 && meatU == 0:
		aromaLabel = "Manis Wangi"
	case pelletU > 0 && essenceU == 0 && sweetU == 0 && meatU == 0 && fishProtU == 0 && nutU == 0 && creamyU == 0:
		aromaLabel = "Hambar Pelet Polos"
	}

	// Authentic Galatama Cross-Species Flavor Chemistry:
	// - Pure sweet/creamy bait without meat/amis: Lele Sangkuriang strongly dislikes it!
	if sweetU > 0 && meatU == 0 && essenceU == 0 && fishProtU == 0 {
		blendedAffinity["lele_master"] = math.Max(0.22, round2(blendedAffinity["lele_master"]*0.48))
	}
	// - Heavy raw meat/amis without sweet/deho balance: Ikan Mas is wary and avoids it!
	if meatU > 0 && fishProtU == 0 && sweetU == 0 {
		blendedAffinity["ikan_mas"] = math.Max(0.24, round2(blendedAffinity["ikan_mas"]*0.55))
		blendedAffinity["ikan_mas_babon"] = math.Max(0.26, round2(blendedAffinity["ikan_mas_babon"]*0.58))
	}
	// - Nutty bait shines for Bawal; creamy+sweet shines for Patin!
	if nutU > 0 && !overdosed {
		blendedAffinity["bawal"] = math.Min(1.72, round2(blendedAffinity["bawal"]*1.16))
	}
	if creamyU > 0 && !overdosed {
		blendedAffinity["patin"] = math.Min(1.72, round2(blendedAffinity["patin"]*1.15))
	}
	if plainFlourOnly {
		for k := range blendedAffinity {
			blendedAffinity[k] = 0.28
		}
	}

	// Water Stability (seconds on hook before dissolving)
	waterStab := 24.0 + stickiness*36.0 + firmness*28.0 - waterDev*26.0
	if texClass == "crumbly_bait" {
		waterStab = 14.0
	}
	waterStab = clampF(waterStab, 12.0, 92.0)

	// Hook Tip Exposure based on bait size & dough stiffness
	hookExp := 0.68
	weightRatio := 1.03
	switch baitSize {
	case "small":
		hookExp = 0.82
		weightRatio = 0.96
	case "large":
		hookExp = 0.44 - (stickiness * 0.14)
		weightRatio = 1.12
	default:
		hookExp = 0.66 - (math.Max(0, stickiness-0.75) * 0.25)
		weightRatio = 1.04
	}
	hookExp = clampF(hookExp, 0.20, 0.90)

	// Evaluate overall Recipe Quality Tier: poor | average | good | specialized
	quality := "average"
	rejection := 0.24
	attractionLabel := "Sedang"
	recipeAdvice := "Resep standar — cocok untuk pemanasan, tambahkan bahan spesialis untuk menarik Babon."

	if overdosed || texClass == "crumbly_bait" || baseSolid == 0 || plainFlourOnly {
		quality = "poor"
		rejection = 0.84
		attractionLabel = "Sangat Rendah (Ditolak Ikan)"
		if overdosed {
			recipeAdvice = "AWAS OVERDOSIS ESSEN! Aroma terlalu menyengat — ikan akan menjauh & menolak makan."
		} else if plainFlourOnly {
			recipeAdvice = "Adonan tepung polos tanpa aroma/protein — ikan tidak tertarik sama sekali."
		} else {
			recipeAdvice = "Adonan terlalu kering/rapuh — umpan hancur di air sebelum dimakan ikan!"
		}
		// Severely penalize affinity on ruined/overdosed batches so fish truly refuse it!
		for k, v := range blendedAffinity {
			blendedAffinity[k] = math.Max(0.20, round2(v*0.32))
		}
	} else if baseSolid >= 1 && (essenceU >= 1 || sweetU >= 1 || meatU >= 1 || fishProtU >= 1 || nutU >= 1 || creamyU >= 1) && waterDev <= 0.20 {
		hasSpecialist := meatU >= 1 || fishProtU >= 1 || nutU >= 1 || creamyU >= 1 || proteinU >= 1
		if (binderU >= 1 || hasSpecialist) && len(ingIDs) >= 3 && essenceU <= 2 {
			quality = "specialized"
			rejection = 0.05
			attractionLabel = "Tinggi (Spesialis)"
			recipeAdvice = "Racikan seimbang & tepat takaran — sangat disukai target spesies dan menarik Babon!"
		} else {
			quality = "good"
			rejection = 0.12
			attractionLabel = "Tinggi"
			recipeAdvice = "Racikan bagus! Sesuaikan dengan target spesies kolam agar sambaran makin cepat."
		}
	}

	disliked := collectDislikedSpecies(blendedAffinity)
	if len(disliked) > 0 && quality != "poor" {
		recipeAdvice = "Kurang disukai: " + strings.Join(disliked, ", ") + ". Cocok untuk target utama."
	}

	bindingLabel := "Baik"
	if waterStab >= 66.0 {
		bindingLabel = "Sangat Kuat"
	} else if waterStab < 26.0 {
		bindingLabel = "Rapuh"
	} else if waterStab < 42.0 {
		bindingLabel = "Cukup"
	}

	return BaitPhysicsProfile{
		TextureClass:      texClass,
		TextureLabel:      texLabel,
		AromaLabel:        aromaLabel,
		BindingLabel:      bindingLabel,
		AttractionLabel:   attractionLabel,
		TargetDisplay:     summarizeTargetSpecies(blendedAffinity),
		QualityTier:       quality,
		LiquidRatio:       round2(liquidRatio),
		Firmness:          round2(firmness),
		Stickiness:        round2(stickiness),
		WaterStabilitySec: round2(waterStab),
		HookExposure:      round2(hookExp),
		RejectionChance:   round2(rejection),
		BaitWeightRatio:   round2(weightRatio),
		DislikedSpecies:   disliked,
		RecipeAdvice:      recipeAdvice,
		IngredientIDs:     ingIDs,
		SpeciesAffinity:   blendedAffinity,
	}, nil
}

func (s *Service) LookupBaitProfile(baitItemID string) BaitPhysicsProfile {
	return s.LookupBaitProfileForPlayer("", baitItemID)
}

// LookupBaitProfileForPlayer resolves a crafted bait's authoritative chemistry & ingredient list from cache,
// seamlessly re-hydrating from persistent Store recipes if the server restarted since the bait was mixed.
func (s *Service) LookupBaitProfileForPlayer(userID, baitItemID string) BaitPhysicsProfile {
	cleanID := strings.TrimSpace(baitItemID)
	if cleanID == "" || cleanID == "bait_pelet_standar" {
		return DefaultStarterBaitProfile()
	}
	s.mu.RLock()
	p, ok := s.craftedProfiles[cleanID]
	s.mu.RUnlock()
	if ok {
		return p
	}

	if s.store != nil && strings.TrimSpace(userID) != "" {
		ctx, cancel := context.WithTimeout(context.Background(), 1200*time.Millisecond)
		defer cancel()
		recipes, errR := s.store.ListBaitRecipes(ctx, userID)
		catalog, errC := s.store.ListBaitIngredients(ctx)
		if errR == nil && errC == nil {
			for _, rec := range recipes {
				matchID := rec.BaitItemID == cleanID
				if !matchID && rec.BaitItemID == "" {
					legacySlug := strings.Trim(slugRe.ReplaceAllString(strings.ToLower(rec.RecipeName), "_"), "_")
					matchID = ("bait_oplosan_" + legacySlug) == cleanID
				}
				if matchID {
					eval, errE := EvaluateBaitRecipe(catalog, rec.IngredientRatios, rec.LiquidRatio, rec.KneadLevel, rec.BaitSize)
					if errE == nil {
						s.mu.Lock()
						s.craftedProfiles[cleanID] = eval
						s.mu.Unlock()
						return eval
					}
				}
			}
		}
	}
	return DefaultStarterBaitProfile()
}

func recipeChemistryFingerprint(ingredients map[string]int, liquidRatio, kneadLevel float64, baitSize string) string {
	keys := make([]string, 0, len(ingredients))
	for k, q := range ingredients {
		if q > 0 {
			keys = append(keys, k)
		}
	}
	sort.Strings(keys)
	var b strings.Builder
	for _, k := range keys {
		fmt.Fprintf(&b, "%s:%d;", k, ingredients[k])
	}
	fmt.Fprintf(&b, "liq=%.2f;knd=%.2f;sz=%s", round2(liquidRatio), round2(kneadLevel), baitSize)
	sum := sha256.Sum256([]byte(b.String()))
	return hex.EncodeToString(sum[:4])
}

// CraftOplosan preserves backward compatibility with balanced liquid/knead defaults.
func (s *Service) CraftOplosan(
	ctx context.Context,
	userID string,
	recipeName string,
	ingredients map[string]int,
	targetSpecies string,
	saveRecipe bool,
) (*database.InventoryStack, *database.BaitRecipe, error) {
	st, rec, _, err := s.CraftOplosanWithParams(ctx, userID, CraftParams{
		RecipeName:    recipeName,
		Ingredients:   ingredients,
		LiquidRatio:   0.50,
		KneadLevel:    0.58,
		BaitSize:      "medium",
		TargetSpecies: targetSpecies,
		SaveRecipe:    saveRecipe,
	})
	return st, rec, err
}

// CraftOplosanWithParams validates ingredient ownership, evaluates physical dough/aroma properties, deducts ingredients, and produces 5 portions.
func (s *Service) CraftOplosanWithParams(
	ctx context.Context,
	userID string,
	params CraftParams,
) (*database.InventoryStack, *database.BaitRecipe, BaitPhysicsProfile, error) {
	cleanName := strings.TrimSpace(params.RecipeName)
	if len(cleanName) < 3 || len(cleanName) > 32 {
		return nil, nil, BaitPhysicsProfile{}, ErrInvalidRecipeName
	}

	catalog, err := s.store.ListBaitIngredients(ctx)
	if err != nil {
		return nil, nil, BaitPhysicsProfile{}, err
	}

	profile, err := EvaluateBaitRecipe(catalog, params.Ingredients, params.LiquidRatio, params.KneadLevel, params.BaitSize)
	if err != nil {
		return nil, nil, BaitPhysicsProfile{}, err
	}

	currentInv, err := s.store.ListPlayerInventory(ctx, userID)
	if err != nil {
		return nil, nil, BaitPhysicsProfile{}, err
	}
	held := make(map[string]int, len(currentInv))
	for _, st := range currentInv {
		if st.ItemType == "bait_ingredient" {
			held[st.ItemID] = st.Quantity
		}
	}

	filteredIngs := make(map[string]int)
	for ingID, qty := range params.Ingredients {
		if qty <= 0 {
			continue
		}
		if held[ingID] < qty {
			return nil, nil, BaitPhysicsProfile{}, database.ErrInsufficientFunds
		}
		filteredIngs[ingID] = qty
	}

	slug := strings.Trim(slugRe.ReplaceAllString(strings.ToLower(cleanName), "_"), "_")
	if slug == "" {
		slug = "oplosan"
	}
	if len(slug) > 28 {
		slug = strings.TrimRight(slug[:28], "_")
	}
	chemHash := recipeChemistryFingerprint(filteredIngs, params.LiquidRatio, params.KneadLevel, params.BaitSize)
	baitItemID := "bait_oplosan_" + slug + "_" + chemHash

	persistName := cleanName
	if !params.SaveRecipe {
		persistName = cleanName + " [" + chemHash + "]"
	}
	recipeModel := database.BaitRecipe{
		UserID:           userID,
		BaitItemID:       baitItemID,
		RecipeName:       persistName,
		IngredientRatios: filteredIngs,
		TargetSpecies:    strings.TrimSpace(params.TargetSpecies),
		LiquidRatio:      profile.LiquidRatio,
		KneadLevel:       round2(params.KneadLevel),
		Firmness:         profile.Firmness,
		BaitSize:         params.BaitSize,
		TextureClass:     profile.TextureClass,
		AromaLabel:       profile.AromaLabel,
		QualityTier:      profile.QualityTier,
		TimesCrafted:     1,
	}

	// Prefer single-transaction atomic craft on stores that support AtomicBaitCrafter (PostgresStore & MemoryStore) (B04).
	if atomicStore, ok := s.store.(database.AtomicBaitCrafter); ok {
		craftedStack, saved, errA := atomicStore.CraftBaitAtomic(ctx, userID, filteredIngs, baitItemID, 5, profile.SpeciesAffinity, recipeModel)
		if errA != nil {
			return nil, nil, BaitPhysicsProfile{}, errA
		}
		s.mu.Lock()
		s.craftedProfiles[baitItemID] = profile
		s.mu.Unlock()
		if !params.SaveRecipe {
			saved = nil
		}
		return craftedStack, saved, profile, nil
	}

	deducted := make(map[string]int, len(filteredIngs))
	rollbackIngredients := func(addedBaitID string) {
		rCtx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()
		if addedBaitID != "" {
			_, _ = s.store.AdjustInventoryItem(rCtx, userID, "prepared_bait", addedBaitID, -5, nil)
		}
		for ingID, qty := range deducted {
			_, _ = s.store.AdjustInventoryItem(rCtx, userID, "bait_ingredient", ingID, qty, nil)
		}
	}

	for ingID, qty := range filteredIngs {
		if _, err := s.store.AdjustInventoryItem(ctx, userID, "bait_ingredient", ingID, -qty, nil); err != nil {
			rollbackIngredients("")
			return nil, nil, BaitPhysicsProfile{}, err
		}
		deducted[ingID] = qty
	}

	s.mu.Lock()
	s.craftedProfiles[baitItemID] = profile
	s.mu.Unlock()

	craftedStack, err := s.store.AdjustInventoryItem(ctx, userID, "prepared_bait", baitItemID, 5, profile.SpeciesAffinity)
	if err != nil {
		rollbackIngredients("")
		return nil, nil, BaitPhysicsProfile{}, err
	}

	// Always persist recipe chemistry metadata keyed to BaitItemID so physics & banned-ingredient checks survive server restarts!
	saved, err := s.store.SaveBaitRecipe(ctx, recipeModel)
	if err != nil {
		rollbackIngredients(baitItemID)
		return nil, nil, BaitPhysicsProfile{}, err
	}
	if !params.SaveRecipe {
		saved = nil
	}
	return craftedStack, saved, profile, nil
}

func collectDislikedSpecies(aff map[string]float64) []string {
	labels := map[string]string{
		"lele_master":    "Lele",
		"bawal":          "Bawal",
		"ikan_mas":       "Ikan Mas",
		"ikan_mas_babon": "Mas Babon",
		"patin":          "Patin",
	}
	out := make([]string, 0, len(labels))
	for k, lbl := range labels {
		if v, ok := aff[k]; ok && v <= 0.72 {
			out = append(out, lbl)
		}
	}
	sort.Strings(out)
	return out
}

func summarizeTargetSpecies(aff map[string]float64) string {
	type pair struct {
		name string
		val  float64
	}
	labels := map[string]string{
		"lele_master":    "Lele",
		"bawal":          "Bawal",
		"ikan_mas":       "Ikan Mas",
		"ikan_mas_babon": "Mas Babon",
		"patin":          "Patin",
	}
	list := make([]pair, 0, len(aff))
	for k, v := range aff {
		if lbl, ok := labels[k]; ok && v > 1.02 {
			list = append(list, pair{name: lbl, val: v})
		}
	}
	sort.Slice(list, func(i, j int) bool {
		if list[i].val != list[j].val {
			return list[i].val > list[j].val
		}
		return list[i].name < list[j].name
	})
	if len(list) == 0 {
		return "Lele, Ikan Mas"
	}
	if len(list) > 2 {
		list = list[:2]
	}
	names := make([]string, len(list))
	for i, p := range list {
		names[i] = p.name
	}
	return strings.Join(names, ", ")
}

func clampF(v, lo, hi float64) float64 {
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

func round2(v float64) float64 {
	return math.Round(v*100) / 100
}
