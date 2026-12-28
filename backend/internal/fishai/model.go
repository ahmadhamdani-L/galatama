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
	BiteStyle        string  `json:"bite_style"` // carp_lift | catfish_slide | bawal_snap | patin_steady
	SpawnWeight      float64 `json:"-"`
	MinWeightKg      float64 `json:"min_weight_kg"`
	MaxWeightKg      float64 `json:"max_weight_kg"`
	TrophyThreshold  float64 `json:"trophy_threshold_kg"`
	LengthFactorCm   float64 `json:"-"`
	LengthExponent   float64 `json:"-"`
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
		BiteStyle:        "carp_lift",
		SpawnWeight:      46.0,
		MinWeightKg:      1.20,
		MaxWeightKg:      4.20,
		TrophyThreshold:  3.80,
		LengthFactorCm:   28.0,
		LengthExponent:   0.33,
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
		BiteStyle:        "bawal_snap",
		SpawnWeight:      22.0,
		MinWeightKg:      2.00,
		MaxWeightKg:      8.40,
		TrophyThreshold:  6.20,
		LengthFactorCm:   25.2,
		LengthExponent:   0.31,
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
		BiteStyle:        "catfish_slide",
		SpawnWeight:      28.0,
		MinWeightKg:      1.80,
		MaxWeightKg:      11.60,
		TrophyThreshold:  7.00,
		LengthFactorCm:   35.5,
		LengthExponent:   0.36,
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
		BiteStyle:        "patin_steady",
		SpawnWeight:      11.0,
		MinWeightKg:      3.40,
		MaxWeightKg:      13.80,
		TrophyThreshold:  9.50,
		LengthFactorCm:   33.8,
		LengthExponent:   0.35,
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
		BiteStyle:        "carp_lift",
		SpawnWeight:      7.0,
		MinWeightKg:      4.80,
		MaxWeightKg:      12.60,
		TrophyThreshold:  7.50,
		LengthFactorCm:   31.0,
		LengthExponent:   0.33,
		BaseStamina:      180.0,
		BurstStrength:    1.05,
		BaseEscapeChance: 0.16,
		GoldPerKg:        55.0,
		BaseXP:           120,
	},
	{
		SpeciesID:        "gurame",
		DisplayName:      "Gurame Soang Galatama",
		BaseRarity:       "uncommon",
		BiteStyle:        "carp_lift",
		SpawnWeight:      12.0,
		MinWeightKg:      1.60,
		MaxWeightKg:      6.40,
		TrophyThreshold:  4.50,
		LengthFactorCm:   24.5,
		LengthExponent:   0.32,
		BaseStamina:      135.0,
		BurstStrength:    0.78,
		BaseEscapeChance: 0.11,
		GoldPerKg:        38.0,
		BaseXP:           68,
	},
	{
		SpeciesID:        "nila_merah",
		DisplayName:      "Nila Merah Bangkok",
		BaseRarity:       "common",
		BiteStyle:        "carp_lift",
		SpawnWeight:      14.0,
		MinWeightKg:      0.95,
		MaxWeightKg:      3.60,
		TrophyThreshold:  2.60,
		LengthFactorCm:   25.0,
		LengthExponent:   0.32,
		BaseStamina:      96.0,
		BurstStrength:    0.64,
		BaseEscapeChance: 0.09,
		GoldPerKg:        30.0,
		BaseXP:           44,
	},
	{
		SpeciesID:        "arapaima",
		DisplayName:      "Arapaima Gigas (Event Boss)",
		BaseRarity:       "legendary",
		BiteStyle:        "patin_steady",
		SpawnWeight:      2.5,
		MinWeightKg:      10.50,
		MaxWeightKg:      26.80,
		TrophyThreshold:  15.00,
		LengthFactorCm:   46.0,
		LengthExponent:   0.37,
		BaseStamina:      235.0,
		BurstStrength:    1.25,
		BaseEscapeChance: 0.19,
		GoldPerKg:        82.0,
		BaseXP:           240,
	},
}

type RolledFish struct {
	Profile          SpeciesProfile
	Zone             string
	WeightKg         float64
	LengthCm         float64
	SizeTier         string // small | medium | large | babon | rare_trophy
	Rarity           string
	IsTrophy         bool
	HasJackpotRibbon bool
	RibbonBonusGold  int64
	RigType          string // float | glosor
	DepthSetting     string // shallow | mid | bottom
	BiteDelaySec     float64
	BiteWindowSec    float64
	Intensity        string
	BiteStyle        string
	BaitSuitability  float64 // Effective species affinity to this bait (0.20..1.72)
	RejectFirstPass  bool
	RefuseCompletely bool // True when bait is ruined/wrong species and fish sniffs then leaves without biting (real zonk!)
	HasFalseRub      bool
	HotspotBonus     float64
	ScentPlumeBonus  float64
	Spooked          bool
	ApproachAngleRad float64
}

// PondHotspot represents an authoritative dynamic micro-school of fish ("titik kumpul / blukutuk") moving inside a pond room.
type PondHotspot struct {
	ID       string  `json:"id"`
	ClueKind string  `json:"clue_kind"` // blukutuk_aerator | blukutuk_lumpur | klepek_permukaan
	X        float64 `json:"x"`
	Z        float64 `json:"z"`
	RadiusM  float64 `json:"radius_m"`
	Strength float64 `json:"strength"` // 0.4 .. 1.0
	VelX     float64 `json:"-"`
	VelZ     float64 `json:"-"`
}

func NewDefaultPondHotspots(rng *rand.Rand) []PondHotspot {
	jitter := func(amp float64) float64 {
		if rng == nil {
			return 0
		}
		return (rng.Float64()*2.0 - 1.0) * amp
	}
	return []PondHotspot{
		{
			ID:       "hs_aerator_west",
			ClueKind: "blukutuk_aerator",
			X:        -13.2 + jitter(1.8),
			Z:        0.4 + jitter(1.6),
			RadiusM:  4.6,
			Strength: 0.92,
			VelX:     0.18,
			VelZ:     0.14,
		},
		{
			ID:       "hs_aerator_east",
			ClueKind: "blukutuk_aerator",
			X:        13.2 + jitter(1.8),
			Z:        -0.4 + jitter(1.6),
			RadiusM:  4.6,
			Strength: 0.90,
			VelX:     -0.16,
			VelZ:     -0.15,
		},
		{
			ID:       "hs_deep_palung",
			ClueKind: "blukutuk_lumpur",
			X:        jitter(6.0),
			Z:        jitter(2.2),
			RadiusM:  5.2,
			Strength: 0.96,
			VelX:     0.28,
			VelZ:     0.12,
		},
		{
			ID:       "hs_bank_cruise_n",
			ClueKind: "klepek_permukaan",
			X:        -6.5 + jitter(5.0),
			Z:        -7.4 + jitter(1.2),
			RadiusM:  4.2,
			Strength: 0.82,
			VelX:     0.34,
			VelZ:     0.08,
		},
		{
			ID:       "hs_bank_cruise_s",
			ClueKind: "klepek_permukaan",
			X:        6.5 + jitter(5.0),
			Z:        7.4 + jitter(1.2),
			RadiusM:  4.2,
			Strength: 0.82,
			VelX:     -0.32,
			VelZ:     -0.08,
		},
	}
}

// StepPondHotspots advances fish school drift every 1s according to weather & dissolved oxygen patterns.
func StepPondHotspots(hotspots []PondHotspot, weather string, dtSec float64, rng *rand.Rand) {
	isRainOrOvercast := weather == "light_rain" || weather == "overcast" || weather == "tropical_rain"
	for i := range hotspots {
		h := &hotspots[i]
		if rng != nil && rng.Float64() < 0.14 {
			h.VelX += (rng.Float64()*2.0 - 1.0) * 0.12
			h.VelZ += (rng.Float64()*2.0 - 1.0) * 0.09
		}
		h.VelX = math.Max(-0.48, math.Min(0.48, h.VelX))
		h.VelZ = math.Max(-0.28, math.Min(0.28, h.VelZ))
		h.X += h.VelX * dtSec
		h.Z += h.VelZ * dtSec

		// Keep aerator schools orbiting near oxygen-rich paddlewheels during hot clear weather
		if h.ID == "hs_aerator_west" {
			if math.Abs(h.X - -13.5) > 4.5 {
				h.VelX = -h.VelX
				h.X = math.Max(-18.0, math.Min(-9.0, h.X))
			}
			if math.Abs(h.Z) > 4.2 {
				h.VelZ = -h.VelZ
				h.Z = math.Max(-4.2, math.Min(4.2, h.Z))
			}
			if isRainOrOvercast {
				h.Strength = 0.76
			} else {
				h.Strength = 0.96
			}
			continue
		}
		if h.ID == "hs_aerator_east" {
			if math.Abs(h.X-13.5) > 4.5 {
				h.VelX = -h.VelX
				h.X = math.Max(9.0, math.Min(18.0, h.X))
			}
			if math.Abs(h.Z) > 4.2 {
				h.VelZ = -h.VelZ
				h.Z = math.Max(-4.2, math.Min(4.2, h.Z))
			}
			if isRainOrOvercast {
				h.Strength = 0.76
			} else {
				h.Strength = 0.95
			}
			continue
		}

		if h.X < -23.5 || h.X > 23.5 {
			h.VelX = -h.VelX
			h.X = math.Max(-23.5, math.Min(23.5, h.X))
		}
		maxZ := 9.4
		if h.ClueKind == "blukutuk_lumpur" {
			maxZ = 4.6
		}
		if h.Z < -maxZ || h.Z > maxZ {
			h.VelZ = -h.VelZ
			h.Z = math.Max(-maxZ, math.Min(maxZ, h.Z))
		}
		if h.ClueKind == "klepek_permukaan" {
			if isRainOrOvercast {
				h.Strength = 0.94
			} else {
				h.Strength = 0.74
			}
		}
		h.X = math.Round(h.X*100) / 100
		h.Z = math.Round(h.Z*100) / 100
	}
}

// EvaluateHotspotProximity returns normalized [0..1] proximity to the best fish school and whether a heavy cast spooked shallow fish.
func EvaluateHotspotProximity(hotspots []PondHotspot, bobberX, bobberZ, castPower float64, baitSize string) (proximity float64, spooked bool) {
	best := 0.0
	for _, h := range hotspots {
		d := math.Hypot(bobberX-h.X, bobberZ-h.Z)
		rad := math.Max(2.0, h.RadiusM)
		if d <= rad*1.35 {
			score := (1.0 - math.Min(1.0, d/(rad*1.35))) * h.Strength
			if score > best {
				best = score
			}
			if h.ClueKind == "klepek_permukaan" && d < 0.85 && castPower > 0.84 && baitSize == "large" {
				spooked = true
			}
		}
	}
	return math.Round(best*100) / 100, spooked
}

type EncounterRollContext struct {
	PondID           string
	Weather          string
	TimeOfDay        string // "day" | "dusk" | "night"
	RigType          string // "float" | "glosor"
	DepthSetting     string // "shallow" | "mid" | "bottom"
	WaterTempC       float64
	WindSpeedMPS     float64
	Turbidity        float64
	Zone             string
	PlayerLevel      int
	BaitAffinity     map[string]float64
	BaitQualityTier  string // poor | average | good | specialized
	AromaLabel       string
	PreferredAroma   string
	BaitPressure     float64 // 0..1 room-wide saturation of this exact aroma
	HotspotProximity float64 // 0..1 accuracy to live fish blukutuk hotspot
	ScentPlume       float64 // 0..1 angler's consistent spot-baiting ("nitik") buildup
	LineVisibility   float64 // 0..1 line thickness/visibility in water
	HeavySplashSpook bool
	RejectionChance  float64
	DelayScale       float64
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
	isNight := ctx.TimeOfDay == "night"
	isDusk := ctx.TimeOfDay == "dusk"
	isWindy := ctx.WindSpeedMPS >= 2.6
	rigType := ctx.RigType
	if rigType != "glosor" {
		rigType = "float"
	}
	depthSetting := ctx.DepthSetting
	if depthSetting != "shallow" && depthSetting != "bottom" {
		depthSetting = "mid"
	}
	if rigType == "glosor" {
		depthSetting = "bottom" // Glosor ledgering rig rests directly on the pond bottom mud!
	}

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
			case "arapaima":
				w *= 0.05
			default:
				w *= 0.25
			}
		} else if ctx.PondID == "pond_cikole" {
			switch sp.SpeciesID {
			case "gurame":
				w *= 2.4
			case "nila_merah":
				w *= 2.1
			case "arapaima":
				w *= 0.05
			}
		} else if ctx.PondID == "pond_subang" {
			switch sp.SpeciesID {
			case "gurame":
				w *= 1.4
			case "nila_merah":
				w *= 1.4
			case "arapaima":
				w *= 0.05
			}
		} else if ctx.PondID == "pond_bogor_vip" || ctx.PondID == "pond_bekasi" {
			if sp.SpeciesID == "arapaima" {
				w *= 2.8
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
		// Authentic Galatama Night Session: nocturnal Lele & Patin surge aggressively after sunset!
		if isNight && (sp.SpeciesID == "lele_master" || sp.SpeciesID == "patin") {
			w *= 1.38
		} else if isDusk && sp.SpeciesID == "ikan_mas_babon" {
			w *= 1.22
		}
		if rigType == "glosor" && (sp.SpeciesID == "lele_master" || sp.SpeciesID == "ikan_mas_babon") {
			w *= 1.18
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

	// Realistic right-skewed ecological weight curve:
	// Most natural catches (~68%) are small/medium "ikan rame", while trophy Babon (7-12kg) are genuinely rare
	// and require species-matching specialized bait, hotspot accuracy, and consistent "nitik" scent plumes!
	chosenAff := 1.0
	if mult, ok := ctx.BaitAffinity[chosen.SpeciesID]; ok && mult > 0 {
		chosenAff = mult
	}
	u := math.Pow(rng.Float64(), 1.85)
	if chosenAff < 0.65 || ctx.BaitQualityTier == "poor" {
		// Wary trophy Babon refuse ruined or wrong-species bait; only small reckless juveniles might ever nibble
		u *= 0.45
	} else if chosenAff >= 1.25 {
		u = math.Min(1.0, u+0.10+math.Min(0.14, (chosenAff-1.25)*0.32))
	} else if chosenAff > 1.08 {
		u = math.Min(1.0, u*1.08)
	}
	if ctx.BaitQualityTier == "specialized" && chosenAff >= 1.15 {
		u = math.Min(1.0, u+0.07)
	}
	if zone == ZoneFarDeep && !isWindy {
		u = math.Min(1.0, u*1.08)
	} else if zone == ZoneNearShore && (isRainOrOvercast || ctx.Turbidity > 0.45) {
		u = math.Min(1.0, u*1.08)
	}
	if ctx.PlayerLevel > 1 {
		skillBonus := math.Min(0.06, float64(ctx.PlayerLevel-1)*0.004)
		u = math.Min(1.0, u*(1.0+skillBonus))
	}
	// Hotspot accuracy & consistent spot-baiting ("nitik") attract larger cautious Babon!
	spotQuality := math.Min(1.0, ctx.HotspotProximity*0.75+ctx.ScentPlume*0.65)
	if spotQuality > 0.35 && chosenAff >= 0.85 {
		u = math.Min(1.0, u+0.14*spotQuality)
	}
	// Ultra-thick visible line slightly reduces wary Babon size ceiling in clear daytime water (mitigated at night!)
	if ctx.LineVisibility > 0.45 && ctx.Turbidity < 0.42 && !isNight {
		u *= 0.90
	}
	if rigType == "glosor" && chosenAff >= 0.85 {
		u = math.Min(1.0, u+0.06) // Wary bottom Babon feed more confidently on sunken Glosor rigs
	}
	if isNight && (chosen.SpeciesID == "lele_master" || chosen.SpeciesID == "patin") && chosenAff >= 0.85 {
		u = math.Min(1.0, u+0.06)
	}
	u = math.Max(0.0, math.Min(1.0, u))

	weight := chosen.MinWeightKg + u*(chosen.MaxWeightKg-chosen.MinWeightKg)
	weight = math.Round(weight*1000) / 1000

	exp := chosen.LengthExponent
	if exp <= 0 {
		exp = 0.34
	}
	length := chosen.LengthFactorCm * math.Pow(weight, exp)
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

	bestAff := math.Max(0.28, math.Min(1.65, chosenAff))
	// Dynamic weather aroma match bonus (only when bait is not ruined)
	if ctx.BaitQualityTier != "poor" && ctx.PreferredAroma != "" && ctx.AromaLabel != "" && ctx.AromaLabel == ctx.PreferredAroma {
		bestAff = math.Min(1.75, bestAff*1.14)
	}

	// Spot accuracy multiplier:
	// - Direct hit on active blukutuk hotspot or established scent plume ("nitik"): fast 0.58x..0.85x bite!
	// - Blind cast into empty water (when hotspots are active): patient 1.60x..2.0x wait!
	spotDelayFactor := 1.0
	if spotQuality >= 0.45 {
		spotDelayFactor = 1.0 - 0.42*spotQuality
	} else if ctx.HotspotProximity == 0 && ctx.ScentPlume == 0 && ctx.WaterTempC > 0 {
		spotDelayFactor = 1.65
	}
	if ctx.HeavySplashSpook {
		spotDelayFactor *= 1.32
	}
	if ctx.LineVisibility > 0.42 && !isNight {
		spotDelayFactor *= 1.0 + (ctx.LineVisibility-0.42)*0.35
	}

	// Depth Stopper ("Stoper Kedalaman") vs active feeding column matching:
	// - Night or Rain: fish hug bottom mud -> "bottom" / "glosor" bites 16% faster; "shallow" waits 26% longer
	// - Hot Clear Day: fish rise toward oxygenated upper/mid column near aerators -> "shallow"/"mid" bites faster
	idealDepth := "mid"
	if isNight || ctx.Weather == "light_rain" {
		idealDepth = "bottom"
	} else if ctx.Weather == "clear" && !isDusk {
		idealDepth = "shallow"
	}
	if depthSetting == idealDepth {
		spotDelayFactor *= 0.84
	} else if (idealDepth == "bottom" && depthSetting == "shallow") || (idealDepth == "shallow" && depthSetting == "bottom" && rigType != "glosor") {
		spotDelayFactor *= 1.26
	}
	if isNight {
		spotDelayFactor *= 0.88
	}

	// Realistic Galatama wait time scaled by genuine bait suitability:
	// - Great species-matched bait (>=1.15): responsive 6.5s - 13.5s
	// - Average bait (0.85..1.15): patient 15.0s - 24.5s
	// - Mismatched / poor bait (<0.85 or poor): slow 33.0s - 52.0s (triggers 30s "bait unsuitable" guidance!)
	var baseDelay float64
	if ctx.BaitQualityTier == "poor" || bestAff < 0.72 {
		baseDelay = 34.0 + rng.Float64()*18.0
	} else if bestAff < 0.90 {
		baseDelay = 25.0 + rng.Float64()*13.0
	} else if bestAff >= 1.15 {
		baseDelay = 6.5 + rng.Float64()*7.0
	} else {
		baseDelay = 14.5 + rng.Float64()*9.5
	}
	rawDelay := baseDelay * zoneTimeFactor * spotDelayFactor
	biteDelay := math.Max(0.08, rawDelay*delayScale)

	// Tighter, skill-based strike timing window: angler must strike cleanly inside the bite window!
	windowSec := 2.15
	intensity := "normal"
	if weight >= 5.8 {
		intensity = "strong"
		windowSec = 1.85
	}
	if rarity == "legendary" {
		intensity = "monster"
		windowSec = 1.60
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

	rejProb := ctx.RejectionChance + ctx.BaitPressure*0.20
	if chosenAff < 0.72 {
		// Species actively dislikes this bait flavor/ingredient mix!
		rejProb += (0.78 - chosenAff) * 0.95
	}
	if ctx.BaitQualityTier == "poor" {
		rejProb = math.Max(rejProb, 0.82)
	}
	if ctx.BaitQualityTier != "poor" && ctx.PreferredAroma != "" && ctx.AromaLabel == ctx.PreferredAroma {
		rejProb = math.Max(0.0, rejProb-0.08)
	}
	if rejProb < 0 {
		rejProb = 0
	}
	rejProb = math.Min(0.94, rejProb)
	rejectFirst := rejProb > 0 && rng.Float64() < rejProb
	// Authentic "Ikan Ogah Makan (Zonk)": ruined bait or strongly mismatched species flavor causes total refusal!
	refuseCompletely := false
	if rejectFirst && (ctx.BaitQualityTier == "poor" || chosenAff < 0.56) {
		if rng.Float64() < 0.78 {
			refuseCompletely = true
		}
	}
	hasFalseRub := !rejectFirst && (chosen.SpeciesID == "lele_master" || chosen.SpeciesID == "patin" || spotQuality > 0.3) && rng.Float64() < 0.34
	approachAngle := (rng.Float64()*2.0 - 1.0) * 0.65

	// Authentic Galatama "Ikan Berpita" (Committee Ribbon-Tagged Jackpot Fish): ~15% of large/babon fish carry a prize ribbon!
	hasRibbon := weight >= 4.2 && rng.Float64() < 0.15
	var ribbonGold int64
	if hasRibbon {
		ribbonGold = 250
	}

	return RolledFish{
		Profile:          chosen,
		Zone:             zone,
		WeightKg:         weight,
		LengthCm:         length,
		SizeTier:         sizeTier,
		Rarity:           rarity,
		IsTrophy:         isTrophy,
		HasJackpotRibbon: hasRibbon,
		RibbonBonusGold:  ribbonGold,
		RigType:          rigType,
		DepthSetting:     depthSetting,
		BiteDelaySec:     biteDelay,
		BiteWindowSec:    windowSec,
		Intensity:        intensity,
		BiteStyle:        chosen.BiteStyle,
		BaitSuitability:  round2AI(chosenAff),
		RejectFirstPass:  rejectFirst,
		RefuseCompletely: refuseCompletely,
		HasFalseRub:      hasFalseRub,
		HotspotBonus:     ctx.HotspotProximity,
		ScentPlumeBonus:  ctx.ScentPlume,
		Spooked:          ctx.HeavySplashSpook,
		ApproachAngleRad: approachAngle,
	}
}

func round2AI(v float64) float64 {
	return math.Round(v*100) / 100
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
