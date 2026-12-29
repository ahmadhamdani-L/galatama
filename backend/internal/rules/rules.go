package rules

import (
	"fmt"
	"strconv"
	"strings"

	"galatama/backend/internal/database"
)

// ViolationType enumerates authoritative Galatama rule violations.
type ViolationType string

const (
	ViolationIllegalBait      ViolationType = "illegal_bait"
	ViolationIllegalHook      ViolationType = "illegal_hook"
	ViolationMultipleRods     ViolationType = "multiple_active_rods"
	ViolationInvalidZone      ViolationType = "invalid_fishing_zone"
	ViolationInvalidCastPos   ViolationType = "invalid_casting_position"
	ViolationIllegalEquipment ViolationType = "illegal_equipment"
	ViolationInvalidCatch     ViolationType = "invalid_catch_submission"
	ViolationFoulHook         ViolationType = "fish_foul_hooking"
)

// PenaltyType enumerates server-enforced competition penalties.
type PenaltyType string

const (
	PenaltyWarning          PenaltyType = "warning"
	PenaltyInvalidCatch     PenaltyType = "invalid_catch"
	PenaltyScoreRejection   PenaltyType = "score_rejection"
	PenaltyDisqualification PenaltyType = "tournament_disqualification"
)

// HookLocation represents the 6 anatomical regions where a hook can lodge on a fish.
type HookLocation string

const (
	HookNone  HookLocation = ""
	HookMouth HookLocation = "mouth" // ONLY valid tournament catch location ("Sah Makan di Mulut")
	HookHead  HookLocation = "head"  // Foul hook
	HookBody  HookLocation = "body"  // Foul hook ("Nyangkut Badan")
	HookFin   HookLocation = "fin"   // Foul hook ("Nyangkut Sirip")
	HookTail  HookLocation = "tail"  // Foul hook ("Nyangkut Ekor")
	HookGill  HookLocation = "gill"  // Foul hook ("Nyangkut Area Insang")
)

func (h HookLocation) IsMouthValid() bool {
	return h == HookMouth
}

func (h HookLocation) IndonesianLabel() string {
	switch h {
	case HookMouth:
		return "Mulut Ikan (SAH)"
	case HookHead:
		return "Luar Kepala (TIDAK SAH / FOUL HOOK)"
	case HookBody:
		return "Badan Ikan (TIDAK SAH / NYANGKUT)"
	case HookFin:
		return "Sirip Ikan (TIDAK SAH / NYANGKUT)"
	case HookTail:
		return "Ekor Ikan (TIDAK SAH / NYANGKUT)"
	case HookGill:
		return "Area Insang (TIDAK SAH / FOUL HOOK)"
	default:
		return "Tidak Terkait"
	}
}

// PondRules defines the configurable Galatama competition rule preset for a specific venue.
// Different Indonesian Galatama ponds follow distinct regional and species-specific regulations.
type PondRules struct {
	PresetID               string   `json:"preset_id"`
	PondID                 string   `json:"pond_id"`
	VenueName              string   `json:"venue_name"`
	BannerTitle            string   `json:"banner_title"`
	BannerTagline          string   `json:"banner_tagline"`
	PrimarySpecies         []string `json:"primary_species"`
	MaxActiveRods          int      `json:"max_active_rods"`
	MaxHooksPerRig         int      `json:"max_hooks_per_rig"`
	AllowedHookTypes       []string `json:"allowed_hook_types"`
	MinHookSizeNumber      int      `json:"min_hook_size_number"` // Smaller number = larger gap (#2 > #6); e.g. min #2 bans #1 garong
	RequireBarbless        bool     `json:"require_barbless"`
	MaxLineTensionKg       float64  `json:"max_line_tension_kg"`
	MaxRodLengthCm         int      `json:"max_rod_length_cm"`
	RigTechnique           string   `json:"rig_technique"` // "float_and_glosor" | "glosor_bottom_only" | "float_pelampung_only"
	AllowChummingBoman     bool     `json:"allow_chumming_boman"`
	MaxChumPerSession      int      `json:"max_chum_per_session"`
	ProhibitedIngredients  []string `json:"prohibited_ingredients"`
	AllowedZones           []string `json:"allowed_zones"`
	MinCastDistanceM       float64  `json:"min_cast_distance_m"`
	MaxCastDistanceM       float64  `json:"max_cast_distance_m"`
	MaxLateralLaneDriftM   float64  `json:"max_lateral_lane_drift_m"`
	RequireMouthHook       bool     `json:"require_mouth_hook"`
	WeighingProcedure      string   `json:"weighing_procedure"`
	MandatoryCatchRelease  bool     `json:"mandatory_catch_and_release"`
	TournamentDurationSec  int      `json:"tournament_duration_sec"`
	TournamentScoringMode  string   `json:"tournament_scoring_mode"`
	BabonThresholdKg       float64  `json:"babon_threshold_kg"`
	JackpotThresholdKg     float64  `json:"jackpot_threshold_kg"`
	JackpotBonusGold       int64    `json:"jackpot_bonus_gold"`
	MaxViolationsBeforeDQ  int      `json:"max_violations_before_dq"`
	SummaryBullets         []string `json:"summary_bullets"`
}

// ViolationVerdict represents an authoritative rule enforcement decision by the server referee.
type ViolationVerdict struct {
	Violated     bool          `json:"violated"`
	Violation    ViolationType `json:"violation,omitempty"`
	Penalty      PenaltyType   `json:"penalty,omitempty"`
	Message      string        `json:"message,omitempty"`
	MessageCode  string        `json:"message_code,omitempty"`
	MessageArgs  []string      `json:"message_args,omitempty"`
	StrikeCount  int           `json:"strike_count,omitempty"`
	Disqualified bool          `json:"disqualified,omitempty"`
}

// DefaultPondRulePresets returns distinct, authentic Indonesian Galatama venue rule configurations.
func DefaultPondRulePresets() map[string]PondRules {
	return map[string]PondRules{
		"pond_jakarta_lele": {
			PresetID:              "preset_galatama_lele_jakarta",
			PondID:                "pond_jakarta_lele",
			VenueName:             "Kolam Utama Galatama Lele Jakarta",
			BannerTitle:           "GALATAMA LELE — PIALA KOTA JAKARTA",
			BannerTagline:         "Mancing Sportif, Raih Prestasi!",
			PrimarySpecies:        []string{"lele_master", "bawal"},
			MaxActiveRods:         1,
			MaxHooksPerRig:        1,
			AllowedHookTypes:      []string{"single_barbless"},
			MinHookSizeNumber:     2,
			RequireBarbless:       true,
			MaxLineTensionKg:      16.0,
			MaxRodLengthCm:        210,
			RigTechnique:          "float_and_glosor",
			AllowChummingBoman:    true,
			MaxChumPerSession:     3,
			ProhibitedIngredients: []string{"ing_kroto_kristal"},
			AllowedZones:          []string{"near_shore", "mid_zone", "far_deep"},
			MinCastDistanceM:      3.5,
			MaxCastDistanceM:      23.5,
			MaxLateralLaneDriftM:  5.5,
			RequireMouthHook:      true,
			WeighingProcedure:     "Timbangan Digital Panitia & Saksi Lapak Sebelah",
			MandatoryCatchRelease: true,
			TournamentDurationSec: 300,
			TournamentScoringMode: "heaviest_single",
			BabonThresholdKg:      5.5,
			JackpotThresholdKg:    8.2,
			JackpotBonusGold:      350,
			MaxViolationsBeforeDQ: 4,
			SummaryBullets: []string{
				"Wajib 1 Joran Aktif & Maksimal 1 Kail Tunggal Tanpa Kait Balik (Barbless)",
				"WAJIB SAH MAKAN DI MULUT — Ikan nyangkut badan/sirip/ekor/insang TIDAK SAH & dilepas",
				"Dilarang memakai Kroto Murni & Kail Garong/Treble Beruit",
				"Boman/Ngebom Pelet dibatasi maks 3x/sesi; Timbang Resmi Panitia & Wajib Catch-and-Release",
			},
		},
		"pond_subang": {
			PresetID:              "preset_galatama_mas_subang",
			PondID:                "pond_subang",
			VenueName:             "Kolam Galatama Subang Jaya",
			BannerTitle:           "GALATAMA LELE & MAS — SUBANG JAYA",
			BannerTagline:         "Mancing Sportif, Raih Prestasi!",
			PrimarySpecies:        []string{"lele_master", "ikan_mas", "ikan_mas_babon", "bawal"},
			MaxActiveRods:         1,
			MaxHooksPerRig:        1,
			AllowedHookTypes:      []string{"single_barbless", "single_standard"},
			MinHookSizeNumber:     2,
			RequireBarbless:       true,
			MaxLineTensionKg:      18.0,
			MaxRodLengthCm:        240,
			RigTechnique:          "float_and_glosor",
			AllowChummingBoman:    true,
			MaxChumPerSession:     5,
			ProhibitedIngredients: []string{},
			AllowedZones:          []string{"near_shore", "mid_zone", "far_deep"},
			MinCastDistanceM:      3.5,
			MaxCastDistanceM:      24.0,
			MaxLateralLaneDriftM:  6.5,
			RequireMouthHook:      true,
			WeighingProcedure:     "Keranjang Timbang Digital Panitia",
			MandatoryCatchRelease: true,
			TournamentDurationSec: 240,
			TournamentScoringMode: "heaviest_single",
			BabonThresholdKg:      5.2,
			JackpotThresholdKg:    8.5,
			JackpotBonusGold:      300,
			MaxViolationsBeforeDQ: 4,
			SummaryBullets: []string{
				"1 Joran Aktif per Lapak, Maksimal 1 Kail Tunggal Barbless (#2–#8)",
				"WAJIB KAIL DI MULUT — Foul-hook (badan/ekor/sirip/insang) ditolak dari klasemen",
				"Pelet, Tepung, Essen, Jagung, Vanili & Kroto diperbolehkan; Kail Garong dilarang keras",
				"Ikan ditimbang hidup oleh Panitia lalu wajib dilepas kembali (Catch & Release)",
			},
		},
		"pond_bogor_vip": {
			PresetID:              "preset_telaga_babon_bogor_vip",
			PondID:                "pond_bogor_vip",
			VenueName:             "Telaga Babon Bogor VIP",
			BannerTitle:           "GALATAMA INDUKAN VIP — KOTA BOGOR",
			BannerTagline:         "Junjung Sportivitas, Timbang Jujur!",
			PrimarySpecies:        []string{"ikan_mas_babon", "lele_master", "patin"},
			MaxActiveRods:         1,
			MaxHooksPerRig:        1,
			AllowedHookTypes:      []string{"single_barbless"},
			MinHookSizeNumber:     2,
			RequireBarbless:       true,
			MaxLineTensionKg:      18.0,
			MaxRodLengthCm:        240,
			RigTechnique:          "float_and_glosor",
			AllowChummingBoman:    false,
			MaxChumPerSession:     0,
			ProhibitedIngredients: []string{},
			AllowedZones:          []string{"near_shore", "mid_zone", "far_deep"},
			MinCastDistanceM:      4.0,
			MaxCastDistanceM:      24.0,
			MaxLateralLaneDriftM:  5.2,
			RequireMouthHook:      true,
			WeighingProcedure:     "Sling Basah & Timbangan Presisi 3 Desimal VIP",
			MandatoryCatchRelease: true,
			TournamentDurationSec: 300,
			TournamentScoringMode: "heaviest_single",
			BabonThresholdKg:      6.8,
			JackpotThresholdKg:    9.6,
			JackpotBonusGold:      500,
			MaxViolationsBeforeDQ: 3,
			SummaryBullets: []string{
				"Aturan Ketat VIP: 1 Joran, 1 Kail Barbless Wajib Tanpa Uit, Jalur Lurus Lapak (±5.2m)",
				"Hanya Ikan Terkait Sah di Dalam Mulut yang Masuk Hitungan Indukan & Jackpot",
				"Dilarang Keras Kail Garong/Treble; Diskualifikasi otomatis setelah 3 pelanggaran berat",
			},
		},
		"pond_cikole": {
			PresetID:              "preset_cikole_harian_semi_galatama",
			PondID:                "pond_cikole",
			VenueName:             "Pemancingan Cikole Asri",
			BannerTitle:           "PEMANCINGAN CIKOLE ASRI — HARIAN & KOMUNITAS",
			BannerTagline:         "Santai Mancingnya, Juara Tarikannya!",
			PrimarySpecies:        []string{"ikan_mas", "bawal", "lele_master"},
			MaxActiveRods:         1,
			MaxHooksPerRig:        2,
			AllowedHookTypes:      []string{"single_barbless", "single_standard", "double_rig"},
			MinHookSizeNumber:     2,
			RequireBarbless:       false,
			MaxLineTensionKg:      18.0,
			MaxRodLengthCm:        240,
			RigTechnique:          "float_and_glosor",
			AllowChummingBoman:    true,
			MaxChumPerSession:     5,
			ProhibitedIngredients: []string{},
			AllowedZones:          []string{"near_shore", "mid_zone", "far_deep"},
			MinCastDistanceM:      3.0,
			MaxCastDistanceM:      24.0,
			MaxLateralLaneDriftM:  6.5,
			RequireMouthHook:      true,
			WeighingProcedure:     "Timbangan Pos Panitia Kolam",
			MandatoryCatchRelease: true,
			TournamentDurationSec: 240,
			TournamentScoringMode: "total_weight",
			BabonThresholdKg:      4.5,
			JackpotThresholdKg:    7.8,
			JackpotBonusGold:      220,
			MaxViolationsBeforeDQ: 5,
			SummaryBullets: []string{
				"Diperbolehkan Rangkaian 1–2 Kail (Double Rig); Kail Garong Treble tetap dilarang",
				"Skor Klasemen berdasarkan Total Berat Tangkapan Sah (Wajib Kail di Mulut)",
				"Bebas meracik seluruh bahan umpan oplosan",
			},
		},
		"pond_bekasi": {
			PresetID:              "preset_arena_master_monster_bekasi",
			PondID:                "pond_bekasi",
			VenueName:             "Arena Master Monster Bekasi",
			BannerTitle:           "ARENA MASTER LELE & PATIN — BEKASI",
			BannerTagline:         "Uji Nyali Tarikan Monster Air Tawar!",
			PrimarySpecies:        []string{"patin", "lele_master", "bawal"},
			MaxActiveRods:         1,
			MaxHooksPerRig:        2,
			AllowedHookTypes:      []string{"single_barbless", "double_rig"},
			MinHookSizeNumber:     2,
			RequireBarbless:       true,
			MaxLineTensionKg:      22.0,
			MaxRodLengthCm:        250,
			RigTechnique:          "float_and_glosor",
			AllowChummingBoman:    true,
			MaxChumPerSession:     2,
			ProhibitedIngredients: []string{"ing_kroto_kristal"},
			AllowedZones:          []string{"mid_zone", "far_deep", "near_shore"},
			MinCastDistanceM:      4.0,
			MaxCastDistanceM:      24.0,
			MaxLateralLaneDriftM:  6.0,
			RequireMouthHook:      true,
			WeighingProcedure:     "Gantungan Timbang Monster Digital",
			MandatoryCatchRelease: true,
			TournamentDurationSec: 300,
			TournamentScoringMode: "heaviest_single",
			BabonThresholdKg:      7.5,
			JackpotThresholdKg:    11.0,
			JackpotBonusGold:      450,
			MaxViolationsBeforeDQ: 4,
			SummaryBullets: []string{
				"Khusus Ikan Monster Lele & Patin: Senar PE hingga 22 kg & Rangkaian 1–2 Kail Barbless",
				"Dilarang menggunakan Kroto; Wajib Sah Makan di Mulut (Foul-hook tidak dihitung)",
			},
		},
	}
}

// ForPond returns the configured PondRules for pondID, falling back to pond_subang if unspecified.
func ForPond(pondID string) PondRules {
	presets := DefaultPondRulePresets()
	if r, ok := presets[strings.TrimSpace(pondID)]; ok {
		return r
	}
	return presets["pond_subang"]
}

// ValidateEquipmentAndBait enforces active pond rules on rod, line, hook, and bait ingredients before baiting or casting.
func (pr PondRules) ValidateEquipmentAndBait(
	activeRodCount int,
	rod database.EquipmentItem,
	line database.EquipmentItem,
	hook database.EquipmentItem,
	ingredientIDs []string,
	currentStrikes int,
) ViolationVerdict {
	if pr.MaxActiveRods > 0 && activeRodCount > pr.MaxActiveRods {
		return pr.buildVerdict(
			ViolationMultipleRods,
			PenaltyWarning,
			fmt.Sprintf("Aturan kolam %s membatasi maksimal %d joran aktif per pemancing.", pr.VenueName, pr.MaxActiveRods),
			currentStrikes+1,
		)
	}

	if pr.MaxLineTensionKg > 0 && line.MaxTensionKg > pr.MaxLineTensionKg+0.01 {
		return pr.buildVerdict(
			ViolationIllegalEquipment,
			PenaltyWarning,
			fmt.Sprintf("Senar %s (%.1f kg) melebihi batas kekuatan senar kolam (maks %.1f kg).", line.Name, line.MaxTensionKg, pr.MaxLineTensionKg),
			currentStrikes+1,
		)
	}

	// Hook restrictions: hook count, barbless rule, hook size, and allowed hook types
	hookType := "single_barbless"
	hookCount := 1
	hookSizeNum := 6
	isBarbless := true
	if hook.Stats != nil {
		if ht := strings.TrimSpace(hook.Stats["hook_type"]); ht != "" {
			hookType = ht
		}
		if hc, err := strconv.Atoi(hook.Stats["max_hooks"]); err == nil && hc > 0 {
			hookCount = hc
		}
		if hs, err := strconv.Atoi(hook.Stats["hook_size"]); err == nil && hs > 0 {
			hookSizeNum = hs
		}
		if bb := strings.TrimSpace(hook.Stats["barbless"]); bb != "" {
			isBarbless = (bb == "true" || bb == "1")
		}
	}

	if pr.RequireBarbless && !isBarbless {
		return pr.buildVerdict(
			ViolationIllegalHook,
			PenaltyWarning,
			fmt.Sprintf("Kail %s memiliki uit/jangkar (barbed) dan DILARANG di %s (wajib kail barbless).", hook.Name, pr.VenueName),
			currentStrikes+1,
		)
	}
	if pr.MaxHooksPerRig > 0 && hookCount > pr.MaxHooksPerRig {
		return pr.buildVerdict(
			ViolationIllegalHook,
			PenaltyWarning,
			fmt.Sprintf("Rangkaian %s memiliki %d mata kail (aturan kolam maksimal %d mata kail).", hook.Name, hookCount, pr.MaxHooksPerRig),
			currentStrikes+1,
		)
	}
	if pr.MinHookSizeNumber > 0 && hookSizeNum < pr.MinHookSizeNumber {
		return pr.buildVerdict(
			ViolationIllegalHook,
			PenaltyWarning,
			fmt.Sprintf("Ukuran kail #%d terlalu besar untuk aturan %s (minimal nomor #%d).", hookSizeNum, pr.VenueName, pr.MinHookSizeNumber),
			currentStrikes+1,
		)
	}
	if len(pr.AllowedHookTypes) > 0 {
		allowed := false
		for _, a := range pr.AllowedHookTypes {
			if a == hookType {
				allowed = true
				break
			}
		}
		if !allowed {
			return pr.buildVerdict(
				ViolationIllegalHook,
				PenaltyWarning,
				fmt.Sprintf("Tipe kail '%s' dilarang menurut aturan panitia %s.", hookType, pr.VenueName),
				currentStrikes+1,
			)
		}
	}

	// Prohibited bait ingredients check
	if len(pr.ProhibitedIngredients) > 0 && len(ingredientIDs) > 0 {
		bannedSet := make(map[string]bool, len(pr.ProhibitedIngredients))
		for _, b := range pr.ProhibitedIngredients {
			bannedSet[b] = true
		}
		for _, ing := range ingredientIDs {
			if bannedSet[ing] {
				return pr.buildVerdict(
					ViolationIllegalBait,
					PenaltyWarning,
					fmt.Sprintf("Bahan umpan '%s' DILARANG oleh aturan %s! Gunakan racikan pelet/tepung/essen yang sah.", ing, pr.VenueName),
					currentStrikes+1,
				)
			}
		}
	}

	_ = rod
	return ViolationVerdict{Violated: false}
}

// ValidateZoneAndCast checks whether the landing zone & distance satisfy the pond's casting restrictions.
func (pr PondRules) ValidateZoneAndCast(zone string, distanceM, lateralDriftM float64, currentStrikes int) ViolationVerdict {
	if pr.MinCastDistanceM > 0 && distanceM < pr.MinCastDistanceM-0.25 {
		return pr.buildVerdict(
			ViolationInvalidCastPos,
			PenaltyWarning,
			fmt.Sprintf("Jarak lemparan %.1fm terlalu dekat bibir lapak (minimal %.1fm).", distanceM, pr.MinCastDistanceM),
			currentStrikes+1,
		)
	}
	if pr.MaxLateralLaneDriftM > 0 && lateralDriftM > pr.MaxLateralLaneDriftM+0.15 {
		return pr.buildVerdict(
			ViolationInvalidCastPos,
			PenaltyWarning,
			fmt.Sprintf("Lemparan menyilang terlalu jauh (%.1fm) melewati batas jalur lapak (maks %.1fm).", lateralDriftM, pr.MaxLateralLaneDriftM),
			currentStrikes+1,
		)
	}
	if len(pr.AllowedZones) > 0 {
		okZone := false
		for _, z := range pr.AllowedZones {
			if z == zone {
				okZone = true
				break
			}
		}
		if !okZone {
			return pr.buildVerdict(
				ViolationInvalidZone,
				PenaltyWarning,
				fmt.Sprintf("Zona memancing '%s' tidak diizinkan pada sesi ini.", zone),
				currentStrikes+1,
			)
		}
	}
	return ViolationVerdict{Violated: false}
}

// ValidateLandedCatch enforces the mandatory Galatama rule: ONLY a mouth-hooked fish is a valid tournament catch.
func (pr PondRules) ValidateLandedCatch(hookLoc HookLocation, isDisqualified bool, currentStrikes int) ViolationVerdict {
	if isDisqualified {
		return ViolationVerdict{
			Violated:     true,
			Violation:    ViolationInvalidCatch,
			Penalty:      PenaltyDisqualification,
			Message:      "Anda telah didiskualifikasi dari sesi turnamen ini akibat akumulasi pelanggaran aturan.",
			MessageCode:  "srv_viol_disqualified",
			StrikeCount:  currentStrikes,
			Disqualified: true,
		}
	}
	if pr.RequireMouthHook && !hookLoc.IsMouthValid() {
		return ViolationVerdict{
			Violated:     true,
			Violation:    ViolationFoulHook,
			Penalty:      PenaltyInvalidCatch,
			Message:      fmt.Sprintf("TIDAK SAH (FOUL HOOK): Kail terkait di %s, bukan di dalam mulut ikan. Skor ditolak & ikan wajib dilepas kembali!", hookLoc.IndonesianLabel()),
			MessageCode:  "srv_viol_foul_hook",
			MessageArgs:  []string{string(hookLoc)},
			StrikeCount:  currentStrikes, // Accidental foul hook rejects catch without auto-DQ unless intentionally snagging with illegal hooks
			Disqualified: false,
		}
	}
	return ViolationVerdict{Violated: false}
}

func (pr PondRules) buildVerdict(v ViolationType, basePenalty PenaltyType, msg string, newStrikes int) ViolationVerdict {
	dq := pr.MaxViolationsBeforeDQ > 0 && newStrikes >= pr.MaxViolationsBeforeDQ
	pen := basePenalty
	if dq {
		pen = PenaltyDisqualification
		msg += " [DISKUALIFIKASI TURNAMEN: Batas maksimum pelanggaran terlampaui!]"
	}
	return ViolationVerdict{
		Violated:     true,
		Violation:    v,
		Penalty:      pen,
		Message:      msg,
		MessageCode:  "srv_viol_" + string(v),
		StrikeCount:  newStrikes,
		Disqualified: dq,
	}
}
