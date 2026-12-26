package fishai

import (
	"math"
	"math/rand"
)

type BehaviorState string

const (
	StateIdle              BehaviorState = "idle"
	StateSwimming          BehaviorState = "swimming"
	StateSearching         BehaviorState = "searching"
	StateDetectingBait     BehaviorState = "detecting_bait"
	StateApproachingBait   BehaviorState = "approaching_bait"
	StateInvestigatingBait BehaviorState = "investigating_bait"
	StateTestingBait       BehaviorState = "testing_bait"
	StateRejectingBait     BehaviorState = "rejecting_bait"
	StateEatingBait        BehaviorState = "eating_bait"
	StateFeeding           BehaviorState = "feeding"
	StateBiting            BehaviorState = "biting"
	StateHooked            BehaviorState = "hooked"
	StateFighting          BehaviorState = "fighting"
	StateExhausted         BehaviorState = "exhausted"
	StateEscaping          BehaviorState = "escaping"
	StateLanded            BehaviorState = "landed"
)

const (
	ZoneNearShore   = "near_shore"
	ZoneMidDistance = "mid_zone"
	ZoneFarDeep     = "far_deep"
)

type SpeciesProfile struct {
	SpeciesID        string  `json:"species_id"`
	DisplayName      string  `json:"display_name"`
	BaseRarity       string  `json:"base_rarity"`
	SpawnWeight      float64 `json:"-"`
	MinWeightKg      float64 `json:"min_weight_kg"`
	MaxWeightKg      float64 `json:"max_weight_kg"`
	TrophyThreshold  float64 `json:"trophy_threshold_kg"`
	LengthFactorCm   float64 `json:"-"`
	BaseStamina      float64 `json:"-"`
	BurstStrength    float64 `json:"-"`
	BaseEscapeChance float64 `json:"-"`
	GoldPerKg        float64 `json:"-"`
	BaseXP           int     `json:"-"`
}

var GalatamaSpeciesCatalog = []SpeciesProfile{
	{
		SpeciesID:        "ikan_mas",
		DisplayName:      "Ikan Mas Rame",
		BaseRarity:       "common",
		SpawnWeight:      46.0,
		MinWeightKg:      1.20,
		MaxWeightKg:      4.20,
		TrophyThreshold:  3.80,
		LengthFactorCm:   28.0,
		BaseStamina:      100.0,
		BurstStrength:    0.65,
		BaseEscapeChance: 0.08,
		GoldPerKg:        28.0,
		BaseXP:           35,
	},
	{
		SpeciesID:        "bawal",
		DisplayName:      "Ikan Bawal Galatama",
		BaseRarity:       "uncommon",
		SpawnWeight:      22.0,
		MinWeightKg:      2.00,
		MaxWeightKg:      8.40,
		TrophyThreshold:  6.20,
		LengthFactorCm:   26.5,
		BaseStamina:      125.0,
		BurstStrength:    0.85,
		BaseEscapeChance: 0.12,
		GoldPerKg:        34.0,
		BaseXP:           55,
	},
	{
		SpeciesID:        "lele_master",
		DisplayName:      "Lele Galatama Sangkuriang",
		BaseRarity:       "rare",
		SpawnWeight:      28.0,
		MinWeightKg:      1.80,
		MaxWeightKg:      11.60,
		TrophyThreshold:  7.00,
		LengthFactorCm:   34.5,
		BaseStamina:      152.0,
		BurstStrength:    0.84,
		BaseEscapeChance: 0.10,
		GoldPerKg:        40.0,
		BaseXP:           72,
	},
	{
		SpeciesID:        "patin",
		DisplayName:      "Ikan Patin sungai Master",
		BaseRarity:       "rare",
		SpawnWeight:      11.0,
		MinWeightKg:      3.40,
		MaxWeightKg:      13.80,
		TrophyThreshold:  9.50,
		LengthFactorCm:   33.0,
		BaseStamina:      165.0,
		BurstStrength:    0.95,
		BaseEscapeChance: 0.14,
		GoldPerKg:        42.0,
		BaseXP:           85,
	},
	{
		SpeciesID:        "ikan_mas_babon",
		DisplayName:      "Ikan Mas Indukan Babon",
		BaseRarity:       "babon",
		SpawnWeight:      7.0,
		MinWeightKg:      4.80,
		MaxWeightKg:      12.60,
		TrophyThreshold:  7.50,
		LengthFactorCm:   31.0,
		BaseStamina:      180.0,
		BurstStrength:    1.05,
		BaseEscapeChance: 0.16,
		GoldPerKg:        55.0,
		BaseXP:           120,
	},
}

type RolledFish struct {
	Profile            SpeciesProfile
	Zone               string
	WeightKg           float64
	LengthCm           float64
	SizeTier           string // small | medium | large | babon | rare_trophy
	Rarity             string
	IsTrophy           bool
	BiteDelaySec       float64
	BiteWindowSec      float64
	Intensity          string
	RejectFirstPass    bool
	ApproachAngleRad   float64
}

type EncounterRollContext struct {
	PondID          string
	Weather         string
	WindSpeedMPS    float64
	Turbidity       float64
	Zone            string
	PlayerLevel     int
	BaitAffinity    map[string]float64
	RejectionChance float64
	DelayScale      float64
}

// RollEncounter preserves backward compatibility and delegates to zone-aware RollEncounterForZone.
func RollEncounter(rng *rand.Rand, pondID, weather string, baitAffinity map[string]float64, delayScale float64) RolledFish {
	return RollEncounterForZone(rng, EncounterRollContext{
		PondID:       pondID,
		Weather:      weather,
		WindSpeedMPS: 1.8,
		Turbidity:    0.35,
		Zone:         ZoneMidDistance,
		PlayerLevel:  1,
		BaitAffinity: baitAffinity,
		DelayScale:   delayScale,
	})
}

// RollEncounterForZone evaluates fishing zone, weather, wind, water turbidity, bait compatibility, and angler skill.
// Long casts are NOT automatically superior: fish feed near banks during rain/wind/high turbidity, cruise mid-zone shelves
// around oplosan chum, and retreat to the far deep trench mainly during calm clear conditions.
func RollEncounterForZone(rng *rand.Rand, ctx EncounterRollContext) RolledFish {
	delayScale := ctx.DelayScale
	if delayScale <= 0 {
		delayScale = 1.0
	}
	zone := ctx.Zone
	if zone == "" {
		zone = ZoneMidDistance
	}

	pondVipBoost := 1.0
	if ctx.PondID == "pond_bogor_vip" || ctx.PondID == "pond_bekasi" {
		pondVipBoost = 1.25
	}

	isRainOrOvercast := ctx.Weather == "light_rain" || ctx.Weather == "overcast" || ctx.Weather == "tropical_rain"
	isWindy := ctx.WindSpeedMPS >= 2.6

	weights := make([]float64, len(GalatamaSpeciesCatalog))
	totalW := 0.0
	for i, sp := range GalatamaSpeciesCatalog {
		w := sp.SpawnWeight
		// Dedicated Galatama Lele Jakarta venue emphasizes Lele Sangkuriang & Bawal populations
		if ctx.PondID == "pond_jakarta_lele" {
			switch sp.SpeciesID {
			case "lele_master":
				w *= 3.8
			case "bawal":
				w *= 1.4
			default:
				w *= 0.25
			}
		}
		if mult, ok := ctx.BaitAffinity[sp.SpeciesID]; ok && mult > 0 {
			// Mid-zone feeding shelf amplifies aroma dispersion slightly
			if zone == ZoneMidDistance && mult > 1.0 {
				w *= 1.0 + (mult-1.0)*1.15
			} else {
				w *= mult
			}
		}
		if sp.BaseRarity == "babon" || sp.BaseRarity == "rare" {
			w *= pondVipBoost
		}

		// Zone-based ecological distribution
		switch zone {
		case ZoneNearShore:
			switch sp.SpeciesID {
			case "lele_master":
				w *= 1.48
			case "bawal":
				w *= 1.32
			case "ikan_mas":
				w *= 1.15
			case "ikan_mas_babon":
				// Babon patrol near overhanging bank cover during rain/dusk/wind!
				if isRainOrOvercast || isWindy {
					w *= 1.30
				} else {
					w *= 0.72
				}
			}
		case ZoneMidDistance:
			switch sp.SpeciesID {
			case "ikan_mas":
				w *= 1.22
			case "bawal":
				w *= 1.20
			case "patin":
				w *= 1.18
			case "ikan_mas_babon":
				w *= 1.15
			}
		case ZoneFarDeep:
			switch sp.SpeciesID {
			case "ikan_mas_babon":
				if !isRainOrOvercast && !isWindy {
					w *= 1.55
				} else {
					w *= 0.92
				}
			case "patin":
				w *= 1.42
			case "ikan_mas":
				w *= 0.78
			case "lele_master":
				w *= 0.75
			}
		}

		if isRainOrOvercast && (sp.SpeciesID == "lele_master" || sp.SpeciesID == "patin") {
			w *= 1.20
		}
		weights[i] = w
		totalW += w
	}

	pick := rng.Float64() * totalW
	chosen := GalatamaSpeciesCatalog[0]
	accum := 0.0
	for i, w := range weights {
		accum += w
		if pick <= accum {
			chosen = GalatamaSpeciesCatalog[i]
			break
		}
	}

	// Skewed beta-like weight roll + tactical zone/skill/luck modifiers
	u := (rng.Float64() + rng.Float64()*0.75) / 1.75
	if mult, ok := ctx.BaitAffinity[chosen.SpeciesID]; ok && mult > 1.15 {
		u = math.Min(1.0, u*1.12)
	}
	if zone == ZoneFarDeep && !isWindy {
		u = math.Min(1.0, u*1.06)
	} else if zone == ZoneNearShore && (isRainOrOvercast || ctx.Turbidity > 0.45) {
		u = math.Min(1.0, u*1.06)
	}
	if ctx.PlayerLevel > 1 {
		skillBonus := math.Min(0.06, float64(ctx.PlayerLevel-1)*0.004)
		u = math.Min(1.0, u*(1.0+skillBonus))
	}

	weight := chosen.MinWeightKg + u*(chosen.MaxWeightKg-chosen.MinWeightKg)
	weight = math.Round(weight*1000) / 1000

	length := chosen.LengthFactorCm * math.Pow(weight, 0.34)
	length = math.Round(length*100) / 100

	isTrophy := weight >= chosen.TrophyThreshold
	rarity := chosen.BaseRarity
	if weight >= chosen.MaxWeightKg*0.90 {
		rarity = "legendary"
		isTrophy = true
	} else if isTrophy && rarity == "common" {
		rarity = "uncommon"
	} else if isTrophy && (rarity == "uncommon" || rarity == "rare") {
		rarity = "babon"
	}

	// Zone activity timing: matching zone to weather yields faster bites; casting deep in windy rain takes longer
	zoneTimeFactor := 1.0
	if zone == ZoneNearShore && (isRainOrOvercast || isWindy) {
		zoneTimeFactor = 0.82
	} else if zone == ZoneFarDeep && (isRainOrOvercast || isWindy) {
		zoneTimeFactor = 1.26
	} else if zone == ZoneMidDistance {
		zoneTimeFactor = 0.94
	}

	bestAff := 1.0
	if mult, ok := ctx.BaitAffinity[chosen.SpeciesID]; ok && mult > 1.0 {
		bestAff = math.Min(1.45, mult)
	}
	rawDelay := ((2.1 + rng.Float64()*3.6) * zoneTimeFactor) / bestAff
	biteDelay := math.Max(0.08, rawDelay*delayScale)

	windowSec := 2.5
	intensity := "normal"
	if weight >= 5.8 {
		intensity = "strong"
		windowSec = 2.2
	}
	if rarity == "legendary" {
		intensity = "monster"
		windowSec = 2.0
	}

	// Non-uniform morphological size class (Small / Medium / Large / Babon / Rare Trophy)
	ratio := (weight - chosen.MinWeightKg) / math.Max(0.1, chosen.MaxWeightKg-chosen.MinWeightKg)
	sizeTier := "medium"
	switch {
	case ratio < 0.22:
		sizeTier = "small"
	case ratio < 0.48:
		sizeTier = "medium"
	case ratio < 0.72:
		sizeTier = "large"
	case ratio < 0.90:
		sizeTier = "babon"
	default:
		sizeTier = "rare_trophy"
	}

	rejProb := ctx.RejectionChance
	if rejProb < 0 {
		rejProb = 0
	}
	rejectFirst := rejProb > 0 && rng.Float64() < rejProb
	approachAngle := (rng.Float64()*2.0 - 1.0) * 0.65

	return RolledFish{
		Profile:          chosen,
		Zone:             zone,
		WeightKg:         weight,
		LengthCm:         length,
		SizeTier:         sizeTier,
		Rarity:           rarity,
		IsTrophy:         isTrophy,
		BiteDelaySec:     biteDelay,
		BiteWindowSec:    windowSec,
		Intensity:        intensity,
		RejectFirstPass:  rejectFirst,
		ApproachAngleRad: approachAngle,
	}
}

// PreBiteStateForProgress maps normalized pre-bite elapsed progress [0..1) across authentic feeding behavior states.
func PreBiteStateForProgress(progress float64) BehaviorState {
	switch {
	case progress < 0.14:
		return StateSwimming
	case progress < 0.30:
		return StateSearching
	case progress < 0.46:
		return StateDetectingBait
	case progress < 0.64:
		return StateApproachingBait
	case progress < 0.80:
		return StateInvestigatingBait
	case progress < 0.93:
		return StateTestingBait
	default:
		return StateEatingBait
	}
}
