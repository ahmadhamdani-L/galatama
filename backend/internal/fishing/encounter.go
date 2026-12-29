package fishing

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"math"
	mrand "math/rand"
	"time"

	"galatama/backend/internal/fishai"
	"galatama/backend/internal/player"
	"galatama/backend/internal/rules"
)

type FightPhase string

const (
	PhaseNone          FightPhase = "none"
	PhaseStrike        FightPhase = "strike"
	PhaseRun           FightPhase = "fish_run"
	PhaseMudDive       FightPhase = "mud_dive"
	PhasePumpReel      FightPhase = "pump_and_reel"
	PhaseExhausted     FightPhase = "exhausted"
	PhaseRecoveryBurst FightPhase = "recovery_burst"
	PhaseNettable      FightPhase = "nettable"
	PhaseResolved      FightPhase = "resolved"
)

var (
	ErrMustSitToCast        = errors.New("sit at a fishing station (lapak #1-#50) before casting")
	ErrHookNotBaited        = errors.New("prepare and attach bait onto your hook before casting")
	ErrAlreadyFishing       = errors.New("finish or retrieve active cast before casting again")
	ErrNoActiveEncounter    = errors.New("no active fishing encounter")
	ErrEncounterMismatch    = errors.New("encounter id does not match active cast")
	ErrFishTooFarToLand     = errors.New("reel fish within 2.6 meters of station before landing")
	ErrFishNotHooked        = errors.New("fish is not hooked")
	ErrInvalidActionValue   = errors.New("non-finite or out-of-range fishing input rejected")
	ErrInvalidCastDirection = errors.New("cast direction is outside your station's valid pond lane")
)

type GearStats struct {
	RodID             string
	ReelID            string
	LineID            string
	HookID               string
	BaitID               string
	MaxTensionKg         float64
	LinePowerKg          float64 // Actual breaking strength of the equipped line (kg)
	RodPowerKg           float64 // Actual blank bending/breaking strength of the equipped rod (kg)
	CastDistanceM        float64
	DragSmoothness       float64
	LineAeroFactor       float64
	LineVisibility       float64 // 0.12 (stealth 6lb) .. 0.55 (thick rope)
	LineStretch          float64 // 0.14 (monofilament) | 0.07 (fluorocarbon) | 0.02 (PE braided)
	IsBarbless           bool
	BaitWeightRatio      float64
	DurabilityRatio      float64
	RodDurabilityCurrent int
	HookExposure         float64
	WaterStabilitySec float64
	BaitQualityTier   string
	BaitTextureClass  string
	PlayerLevel       int
}

type CastInput struct {
	StationID       int
	StationTf       player.Transform
	Power           float64
	DirX            float64
	DirZ            float64
	ReleaseAngleDeg float64
	RigType         string // "float" | "glosor"
	Gear            GearStats
	WindDirX        float64
	WindDirZ        float64
	WindSpeedMPS    float64
}

type CastValidation struct {
	BobberX          float64 `json:"bobber_x"`
	BobberZ          float64 `json:"bobber_z"`
	DistanceM        float64 `json:"distance_m"`
	Power            float64 `json:"power"`
	Zone             string  `json:"zone"`
	FlightDurationMs int     `json:"flight_ms"`
}

// ZoneForDistance classifies authoritative cast distance into Near-Shore, Mid-Distance, or Far-Deep fishing zones.
func ZoneForDistance(distanceM float64) string {
	switch {
	case distanceM < 8.8:
		return fishai.ZoneNearShore
	case distanceM < 15.8:
		return fishai.ZoneMidDistance
	default:
		return fishai.ZoneFarDeep
	}
}

// ValidateAndComputeCast preserves backward compatibility while delegating to the full multi-factor ballistic model.
func ValidateAndComputeCast(stationID int, stationTf player.Transform, power, dirX, dirZ, reqDist, maxCastDistM float64) (CastValidation, error) {
	_ = reqDist
	return ValidateAndComputeCastWithEnv(CastInput{
		StationID:       stationID,
		StationTf:       stationTf,
		Power:           power,
		DirX:            dirX,
		DirZ:            dirZ,
		ReleaseAngleDeg: 42.0,
		Gear: GearStats{
			CastDistanceM:   maxCastDistM,
			DragSmoothness:  0.78,
			LineAeroFactor:  1.0,
			BaitWeightRatio: 1.0,
			DurabilityRatio: 1.0,
			PlayerLevel:     1,
		},
	})
}

// ValidateAndComputeCastWithEnv computes authoritative cast landing coordinates, zone, and flight time from:
// casting power (short/medium/long), rod capability, reel smoothness, line aerodynamics, bait weight,
// release loft angle, player skill level, equipment durability, and wind vector, while enforcing station lane & pond boundaries.
func ValidateAndComputeCastWithEnv(in CastInput) (CastValidation, error) {
	if in.StationID < 1 || in.StationID > player.MaxStationsPerPond {
		return CastValidation{}, ErrMustSitToCast
	}
	if math.IsNaN(in.Power) || math.IsInf(in.Power, 0) ||
		math.IsNaN(in.DirX) || math.IsInf(in.DirX, 0) ||
		math.IsNaN(in.DirZ) || math.IsInf(in.DirZ, 0) ||
		math.IsNaN(in.ReleaseAngleDeg) || math.IsInf(in.ReleaseAngleDeg, 0) {
		return CastValidation{}, ErrInvalidActionValue
	}
	if in.Power < 0.05 || in.Power > 1.05 {
		return CastValidation{}, ErrInvalidActionValue
	}
	// Reject casts aimed backward onto the bank or violently sideways across other players' lapak lanes (> ~36 deg)
	if in.DirZ < -0.15 || math.Abs(in.DirX) > 0.75 {
		return CastValidation{}, ErrInvalidCastDirection
	}

	clampedPower := clampFloat(in.Power, 0.12, 1.0)
	rodCapM := in.Gear.CastDistanceM
	if rodCapM < 14.0 {
		rodCapM = 20.0
	}
	if rodCapM > 25.0 {
		rodCapM = 25.0
	}

	reelSmooth := in.Gear.DragSmoothness
	if reelSmooth <= 0 {
		reelSmooth = 0.75
	}
	reelFactor := 0.93 + 0.12*clampFloat(reelSmooth, 0.60, 1.0)

	lineAero := in.Gear.LineAeroFactor
	if lineAero <= 0 {
		lineAero = 1.0
	}
	baitWeight := in.Gear.BaitWeightRatio
	if baitWeight <= 0 {
		baitWeight = 1.0
	}
	durability := in.Gear.DurabilityRatio
	if durability <= 0 {
		durability = 1.0
	}
	durabilityFactor := 0.90 + 0.10*clampFloat(durability, 0.0, 1.0)

	lvl := in.Gear.PlayerLevel
	if lvl < 1 {
		lvl = 1
	}
	skillFactor := 1.0 + math.Min(0.08, float64(lvl-1)*0.005)

	angleDeg := in.ReleaseAngleDeg
	if angleDeg <= 0 {
		angleDeg = 42.0
	}
	angleDeg = clampFloat(angleDeg, 18.0, 68.0)
	// Ballistic loft efficiency peaks around 42 degrees
	angleDiffRad := (angleDeg - 42.0) * (math.Pi / 180.0)
	angleFactor := clampFloat(math.Cos(angleDiffRad*1.25), 0.80, 1.0)

	// Calibrated distance curve:
	// 20% power -> ~4.4-5.4m (Near-Shore)
	// 50% power -> ~10.8-12.6m (Mid-Zone)
	// 80% power -> ~16.8-19.5m (Far-Deep)
	// 100% power -> ~20.2-23.6m (Max Far-Deep)
	minCastM := 2.2
	effectiveMaxM := rodCapM * reelFactor * lineAero * baitWeight * durabilityFactor * skillFactor * angleFactor
	effectiveMaxM = clampFloat(effectiveMaxM, 15.0, 23.8)
	powerCurve := math.Pow(clampedPower, 0.94)
	carryDist := minCastM + powerCurve*(effectiveMaxM-minCastM)

	// Forward vector across the pond from the angler's bank
	forwardZ := 1.0
	if in.StationID > 25 {
		forwardZ = -1.0
	}
	// North bank faces +Z (right is -X, left is +X); DirX is world-X lateral aim offset
	latX := clampFloat(in.DirX, -0.58, 0.58)
	norm := math.Hypot(latX, forwardZ)
	nx := latX / norm
	nz := forwardZ / norm

	// Wind vector influence (heavier oplosan bait & sunken Glosor sinkers resist wind drift)
	windResist := 1.0 / clampFloat(baitWeight, 0.85, 1.20)
	if in.RigType == "glosor" {
		windResist *= 0.42
	}
	windAlong := (in.WindDirX*nx + in.WindDirZ*nz) * in.WindSpeedMPS
	windCrossX := in.WindDirX * in.WindSpeedMPS
	carryDist += windAlong * 0.28 * clampedPower * windResist
	carryDist = clampFloat(carryDist, 3.6, 23.8)

	bx := in.StationTf.X + nx*carryDist + windCrossX*0.16*clampedPower*windResist
	bz := in.StationTf.Z + nz*carryDist

	// Enforce station sector etiquette (max 6.5m lateral drift from own lapak) and pond water bounds
	bx = clampFloat(bx, in.StationTf.X-6.5, in.StationTf.X+6.5)
	bx = clampFloat(bx, -26.8, 26.8)
	bz = clampFloat(bz, -10.8, 10.8)

	actualDist := math.Hypot(bx-in.StationTf.X, bz-in.StationTf.Z)
	flightMs := 420 + int(math.Round(actualDist*26.0))

	return CastValidation{
		BobberX:          round2(bx),
		BobberZ:          round2(bz),
		DistanceM:        round2(actualDist),
		Power:            round2(clampedPower),
		Zone:             ZoneForDistance(actualDist),
		FlightDurationMs: flightMs,
	}, nil
}

// Encounter holds authoritative server state for a single player's cast, feeding cues, bite, hook anatomy, and fight lifecycle.
type Encounter struct {
	EncounterID       string               `json:"encounter_id"`
	PlayerID          string               `json:"player_id"`
	StationID         int                  `json:"station_id"`
	Gear              GearStats            `json:"-"`
	Rolled            fishai.RolledFish    `json:"-"`
	BobberX           float64              `json:"bobber_x"`
	BobberZ           float64              `json:"bobber_z"`
	LateralDriftM     float64              `json:"-"`
	BaitCondition     float64              `json:"bait_condition"`
	HookLocation      rules.HookLocation   `json:"hook_location,omitempty"`
	SpeciesID         string               `json:"-"` // Hidden until landing!
	FishWeightKg      float64              `json:"-"` // Hidden until landing!
	FishStamina       float64              `json:"fish_stamina"`
	MaxStamina        float64              `json:"max_stamina"`
	FightPhase        FightPhase           `json:"fight_phase"`
	AIState           fishai.BehaviorState `json:"ai_state"`
	LineTension       float64              `json:"line_tension"`
	FishDistanceM     float64              `json:"fish_distance_m"`
	RodAngleDeg       float64              `json:"rod_angle_deg"`
	RodSteer          float64              `json:"rod_steer"`
	LateralDriftPosM  float64              `json:"-"`
	CounterSteerGood  bool                 `json:"counter_steer_good"`
	TangleRisk        bool                 `json:"tangle_risk"`
	TangleWarned      bool                 `json:"-"`
	DragConfiguration float64              `json:"drag"`
	ReelRate          float64              `json:"-"`
	HookIntegrity     float64              `json:"hook_integrity"`
	CastAt            time.Time            `json:"-"`
	BiteAt            time.Time            `json:"-"`
	BiteExpiresAt     time.Time            `json:"-"`
	HookedAt          time.Time            `json:"-"`
	BiteAnnounced     bool                 `json:"-"`
	LastCueState      fishai.BehaviorState `json:"-"`
	FalseRubDone      bool                 `json:"-"`
	FalseRubUntil     time.Time            `json:"-"`
	UnsuitableWarned  bool                 `json:"-"`
	PendingRejection  bool                 `json:"-"`
	TwitchCount       int                  `json:"-"`
	LastTwitchAt      time.Time            `json:"-"`
	RejectionCount    int                  `json:"-"`
	RunBurstTimer     float64              `json:"-"`
	OverTensionSec    float64              `json:"-"`
	RodStressSec      float64              `json:"-"`
	RodStressRatio    float64              `json:"rod_stress_ratio"`
	BawalChewSec      float64              `json:"-"`
	BankSurgeDone     bool                 `json:"-"`
	SlackSec          float64              `json:"-"`
	PrevRodAngleDeg   float64              `json:"-"`
	LineOutSpeedMPS   float64              `json:"line_out_speed"`
	RodLoadRatio      float64              `json:"rod_load"`
	HeadshakePulse    bool                 `json:"headshake"`
	FishPullDir       string               `json:"fish_pull_dir,omitempty"`
	FailureReason     string               `json:"failure_reason,omitempty"`
	FightDuration     time.Duration        `json:"-"`
	ResultState       string               `json:"result_state"`
}

func NewEncounter(playerID string, stationID int, cast CastValidation, gear GearStats, rolled fishai.RolledFish, now time.Time) *Encounter {
	var idBuf [8]byte
	_, _ = rand.Read(idBuf[:])
	encID := "enc_" + hex.EncodeToString(idBuf[:])

	biteAt := now.Add(time.Duration(rolled.BiteDelaySec * float64(time.Second)))
	biteExp := biteAt.Add(time.Duration(rolled.BiteWindowSec * float64(time.Second)))

	if gear.MaxTensionKg <= 0 {
		gear.MaxTensionKg = 6.0
	}
	if gear.LinePowerKg <= 0 {
		gear.LinePowerKg = gear.MaxTensionKg
	}
	if gear.RodPowerKg <= 0 {
		gear.RodPowerKg = gear.MaxTensionKg + 0.5
	}
	if gear.LineStretch <= 0 {
		gear.LineStretch = 0.12
	}
	if gear.DragSmoothness <= 0 {
		gear.DragSmoothness = 0.75
	}
	if gear.WaterStabilitySec <= 0 {
		gear.WaterStabilitySec = 52.0
	}
	if gear.HookExposure <= 0 {
		gear.HookExposure = 0.68
	}

	// Scale stamina by fish size tier so Small Lele fights quickly while Babon/Trophy pulls hard & long
	maxStam := rolled.Profile.BaseStamina
	switch rolled.SizeTier {
	case "small":
		maxStam *= 0.72
	case "large":
		maxStam *= 1.12
	case "babon":
		maxStam *= 1.26
	case "rare_trophy":
		maxStam *= 1.42
	}

	stX := -26.4 + float64((stationID-1)%25)*2.2
	if stationID > 25 {
		stX = 26.4 - float64(stationID-26)*2.2
	}

	return &Encounter{
		EncounterID:       encID,
		PlayerID:          playerID,
		StationID:         stationID,
		Gear:              gear,
		Rolled:            rolled,
		BobberX:           cast.BobberX,
		BobberZ:           cast.BobberZ,
		LateralDriftM:     math.Abs(cast.BobberX - stX),
		BaitCondition:     1.0,
		SpeciesID:         rolled.Profile.SpeciesID,
		FishWeightKg:      rolled.WeightKg,
		FishStamina:       maxStam,
		MaxStamina:        maxStam,
		FightPhase:        PhaseNone,
		AIState:           fishai.StateSwimming,
		LineTension:       0.08,
		FishDistanceM:     cast.DistanceM,
		RodAngleDeg:       45.0,
		DragConfiguration: 0.50,
		ReelRate:          0.0,
		HookIntegrity:     1.0,
		CastAt:            now,
		BiteAt:            biteAt,
		BiteExpiresAt:     biteExp,
		PendingRejection:  rolled.RejectFirstPass,
		ResultState:       "active",
	}
}

// ApplyTwitch lets an angler actively jiggle the bobber while waiting for a bite,
// accelerating the impending bite by 700ms (max 3 times per cast, 2.6s cooldown).
func (e *Encounter) ApplyTwitch(now time.Time) (bool, time.Duration) {
	if e == nil || e.ResultState != "active" || e.FightPhase != PhaseNone || e.BiteAnnounced {
		return false, 0
	}
	if e.TwitchCount >= 3 {
		return false, 0
	}
	if !e.LastTwitchAt.IsZero() && now.Sub(e.LastTwitchAt) < 2600*time.Millisecond {
		return false, 0
	}
	e.TwitchCount++
	e.LastTwitchAt = now
	const bonus = 700 * time.Millisecond
	minBite := now.Add(250 * time.Millisecond)
	nextBite := e.BiteAt.Add(-bonus)
	if nextBite.Before(minBite) {
		nextBite = minBite
	}
	saved := e.BiteAt.Sub(nextBite)
	if saved < 0 {
		saved = 0
	}
	e.BiteAt = nextBite
	return true, saved
}

type StepEvent struct {
	Type        string // "" | "feeding_cue" | "fish_rejected_bait" | "bait_dissolved" | "bite" | "bite_missed" | "fight_tick" | "phase_changed" | "line_snapped" | "escaped"
	PublicEvent string
	Cue         string
}

func (e *Encounter) Step(now time.Time, dtSec float64, rng *mrand.Rand) StepEvent {
	if e.ResultState != "active" {
		return StepEvent{}
	}

	// 1. Pre-hook waiting & multi-stage fish feeding simulation
	if e.HookedAt.IsZero() {
		stab := math.Max(12.0, e.Gear.WaterStabilitySec)
		e.BaitCondition = clamp01(e.BaitCondition - (dtSec / stab))
		if e.BaitCondition <= 0.02 && !e.BiteAnnounced {
			e.BaitCondition = 0.0
			e.AIState = fishai.StateSwimming
			e.ResultState = "bait_dissolved"
			e.FightPhase = PhaseResolved
			return StepEvent{Type: "bait_dissolved", PublicEvent: "line_retrieved", Cue: "bait_dissolved"}
		}

		totalWait := e.BiteAt.Sub(e.CastAt).Seconds()
		progress := 1.0
		if now.Before(e.BiteAt) && totalWait > 0.001 {
			progress = now.Sub(e.CastAt).Seconds() / totalWait
		}

		// Fish investigates & tests the bait, then REJECTS poor/mismatched bait without biting (never skipped by 100ms tick!)
		if e.PendingRejection && progress >= 0.84 {
			e.PendingRejection = false
			e.RejectionCount++
			e.AIState = fishai.StateRejectingBait
			e.BaitCondition = clamp01(e.BaitCondition - 0.18)
			if e.Rolled.RefuseCompletely || e.BaitCondition <= 0.15 || e.RejectionCount >= 2 {
				e.ResultState = "rejected_bait"
				e.FightPhase = PhaseResolved
				return StepEvent{Type: "bait_dissolved", PublicEvent: "line_retrieved", Cue: "fish_rejected_bait_empty"}
			}
			extraWait := math.Max(0.45, e.Rolled.BiteDelaySec*0.85)
			e.CastAt = now
			e.BiteAt = now.Add(time.Duration(extraWait * float64(time.Second)))
			e.BiteExpiresAt = e.BiteAt.Add(time.Duration(e.Rolled.BiteWindowSec * float64(time.Second)))
			e.LastCueState = fishai.StateRejectingBait
			return StepEvent{Type: "fish_rejected_bait", Cue: "fish_rejected_bait"}
		}

		if now.Before(e.BiteAt) {
			nextState := fishai.PreBiteStateForProgress(progress)
			e.AIState = nextState

			// Authentic Galatama "Gesrek Senar" (catfish whiskers/body brushing line before eating):
			// impatient strikes during this window risk empty pull or foul-hooking body/tail!
			if e.Rolled.HasFalseRub && !e.FalseRubDone && progress >= 0.66 && progress < 0.82 {
				e.FalseRubDone = true
				e.FalseRubUntil = now.Add(650 * time.Millisecond)
				return StepEvent{Type: "feeding_cue", Cue: "false_line_rub"}
			}

			// Authentic 30-second quiet-water bait suitability warning:
			// if bait doesn't fit pond species/conditions and angler waits >= 28s, alert them!
			if !e.UnsuitableWarned && e.Rolled.BiteDelaySec >= 24.0 && now.Sub(e.CastAt).Seconds() >= 28.0 {
				e.UnsuitableWarned = true
				return StepEvent{Type: "feeding_cue", Cue: "bait_unsuitable_30s"}
			}

			// Emit subtle anticipation cues as fish approaches & nibbles
			if nextState != e.LastCueState {
				e.LastCueState = nextState
				switch nextState {
				case fishai.StateApproachingBait:
					return StepEvent{Type: "feeding_cue", Cue: "water_ripple"}
				case fishai.StateInvestigatingBait:
					return StepEvent{Type: "feeding_cue", Cue: "line_movement"}
				case fishai.StateTestingBait:
					return StepEvent{Type: "feeding_cue", Cue: "subtle_nibble"}
				}
			}
			return StepEvent{}
		}
		if now.Before(e.BiteExpiresAt) {
			e.AIState = fishai.StateBiting
			if !e.BiteAnnounced {
				e.BiteAnnounced = true
				return StepEvent{Type: "bite", PublicEvent: "bobber_bite"}
			}
			return StepEvent{}
		}
		// Bite window expired without hook set
		e.AIState = fishai.StateEscaping
		e.ResultState = "missed_hook"
		e.FightPhase = PhaseResolved
		return StepEvent{Type: "bite_missed", PublicEvent: "bite_missed"}
	}

	// 2. Active fight physics solver (10 Hz authoritative step — Balanced Tackle & Tarik-Ulur)
	e.FightDuration = now.Sub(e.HookedAt)
	prevPhase := e.FightPhase
	e.LineOutSpeedMPS = 0.0
	e.HeadshakePulse = false

	if e.PrevRodAngleDeg <= 0 {
		e.PrevRodAngleDeg = e.RodAngleDeg
	}
	rodPumpVelocity := math.Max(0.0, (e.RodAngleDeg-e.PrevRodAngleDeg)/math.Max(0.05, dtSec))
	e.PrevRodAngleDeg = e.RodAngleDeg

	e.RunBurstTimer -= dtSec
	staminaRatio := clamp01(e.FishStamina / math.Max(1.0, e.MaxStamina))

	// High rod pump (>= 58 deg) breaks a Lele Babon's mud-dive ("ngebor lumpur") faster!
	if e.FightPhase == PhaseMudDive && e.RodAngleDeg >= 58.0 {
		e.RunBurstTimer -= dtSec * 1.35
	}

	if staminaRatio <= 0.16 {
		// Authentic fish recovery: if angler stops reeling and gives slack to a tired fish, it catches breath & can surge!
		if e.ReelRate < 0.08 && e.FishDistanceM > 2.2 {
			e.FishStamina = math.Min(e.MaxStamina*0.32, e.FishStamina+4.2*dtSec)
			if e.FishStamina/math.Max(1.0, e.MaxStamina) >= 0.22 && rng.Float64() < 0.35 {
				e.AIState = fishai.StateFighting
				e.FightPhase = PhaseRecoveryBurst
				e.RunBurstTimer = 0.85 + rng.Float64()*0.80
				if rng.Float64() < 0.5 {
					e.FishPullDir = "left"
				} else {
					e.FishPullDir = "right"
				}
			}
		}
		if e.FightPhase != PhaseRecoveryBurst {
			e.AIState = fishai.StateExhausted
			if e.FishDistanceM <= 2.5 {
				e.FightPhase = PhaseNettable
			} else {
				e.FightPhase = PhaseExhausted
			}
		}
	} else {
		e.AIState = fishai.StateFighting
		// Species-specific signature 1: Ikan Mas / Mas Babon "Bank Panic Surge" when pulled close to the landing net!
		if (e.SpeciesID == "ikan_mas" || e.SpeciesID == "ikan_mas_babon") && !e.BankSurgeDone && e.FishWeightKg >= 3.8 && e.FishDistanceM <= 4.2 && staminaRatio > 0.16 {
			e.BankSurgeDone = true
			e.FightPhase = PhaseRun
			e.RunBurstTimer = 1.25
			if rng.Float64() < 0.5 {
				e.FishPullDir = "left"
			} else {
				e.FishPullDir = "right"
			}
		} else if e.RunBurstTimer <= 0 {
			// Decide next behavioral burst by species:
			// - Lele / Patin >= 4.2kg: Mud Dive ("Ngebor Lumpur")
			// - Bawal: Aggressive rapid zig-zag runs
			// - Ikan Mas / Babon: Long steady runs
			runChance := 0.30 * staminaRatio * e.Rolled.Profile.BurstStrength
			if e.SpeciesID == "bawal" {
				runChance += 0.10
			}
			isHeavyCatfish := (e.SpeciesID == "lele_master" || e.SpeciesID == "patin") && e.FishWeightKg >= 4.2
			rollBurst := rng.Float64()
			if rollBurst < runChance {
				e.FightPhase = PhaseRun
				if e.SpeciesID == "bawal" {
					e.RunBurstTimer = 0.65 + rng.Float64()*0.75 // Rapid sharp zig-zag bursts
				} else if e.SpeciesID == "ikan_mas" || e.SpeciesID == "ikan_mas_babon" {
					e.RunBurstTimer = 1.25 + rng.Float64()*1.35 // Long sustained carp sprints
				} else {
					e.RunBurstTimer = 0.9 + rng.Float64()*1.3
				}
				if rng.Float64() < 0.5 {
					e.FishPullDir = "left"
				} else {
					e.FishPullDir = "right"
				}
			} else if isHeavyCatfish && staminaRatio > 0.28 && rollBurst < runChance+0.22 {
				e.FightPhase = PhaseMudDive
				e.RunBurstTimer = 0.85 + rng.Float64()*1.10
				e.FishPullDir = "down"
			} else {
				e.FightPhase = PhasePumpReel
				e.RunBurstTimer = 1.1 + rng.Float64()*1.5
				e.FishPullDir = "center"
			}
		} else if e.SpeciesID == "bawal" && e.FightPhase == PhaseRun && rng.Float64() < 0.18 {
			// Bawal flips direction mid-run (zig-zag)
			if e.FishPullDir == "left" {
				e.FishPullDir = "right"
			} else {
				e.FishPullDir = "left"
			}
		}
		if e.FishDistanceM <= 2.5 && e.FightPhase != PhaseRun && e.FightPhase != PhaseMudDive && e.FightPhase != PhaseRecoveryBurst {
			e.FightPhase = PhaseNettable
		}
	}

	if (e.FightPhase == PhaseRun || e.FightPhase == PhaseMudDive || e.FightPhase == PhaseRecoveryBurst) && staminaRatio > 0.20 && rng.Float64() < 0.24 {
		e.HeadshakePulse = true
	}

	// Compute separate LINE load vs ROD blank load (uncapped up to 2.8x so Babon truly punishes undersized tackle!)
	durEff := 1.0
	if e.Gear.DurabilityRatio > 0 && e.Gear.DurabilityRatio < 0.35 {
		durEff = 0.72 + 0.80*e.Gear.DurabilityRatio
	}
	lineCapKg := e.Gear.LinePowerKg
	if lineCapKg <= 0 {
		lineCapKg = e.Gear.MaxTensionKg
	}
	rodCapKg := math.Max(2.5, e.Gear.RodPowerKg*durEff)
	lineLoad := e.FishWeightKg / math.Max(2.0, lineCapKg)
	rodLoad := e.FishWeightKg / rodCapKg
	e.RodLoadRatio = clampFloat(0.22+rodLoad*0.64*(0.45+0.55*staminaRatio), 0.15, 1.85)
	// Light starter rod "bottoms out" under massive Babon weight, reducing lift efficiency & increasing snap danger
	rodLiftEfficiency := durEff
	if rodLoad > 1.10 {
		rodLiftEfficiency = clampFloat((1.16-0.28*rodLoad)*durEff, 0.45, 1.0)
	}

	fishPull := 0.22 + 0.42*math.Min(2.8, lineLoad)*staminaRatio
	if e.FightPhase == PhaseRun || e.FightPhase == PhaseRecoveryBurst {
		fishPull += 0.34 * e.Rolled.Profile.BurstStrength
	} else if e.FightPhase == PhaseMudDive {
		fishPull += 0.24 * e.Rolled.Profile.BurstStrength
	}
	foulTearFactor := 1.0
	if !e.HookLocation.IsMouthValid() && e.HookLocation != rules.HookNone {
		fishPull *= 1.24 // Sideways hydrodynamic resistance on body/tail/fin foul hook
		foulTearFactor = 1.45
	}

	// Optimal rod angle is 40..68 degrees; extreme low (<18) or vertical (>80) increases shock stress
	angleShock := 1.0
	if e.RodAngleDeg < 18.0 || e.RodAngleDeg > 80.0 {
		angleShock = 1.22
	}
	// Monofilament stretch cushions shock spikes; zero-stretch PE braid transfers sharp spikes & crisp pump power
	stretchCushion := 1.0 - clampFloat(e.Gear.LineStretch, 0.0, 0.20)*0.40
	braidDirectBonus := 1.0 + clampFloat(0.12-e.Gear.LineStretch, 0.0, 0.10)*0.75

	// Counter-steer & neighbor lapak lateral lane tracking (Patin sweeps sideways 1.45x faster!)
	lateralSpeedMult := 1.0
	if e.SpeciesID == "patin" {
		lateralSpeedMult = 1.45
	}
	pullAxis := 0.0
	if e.FishPullDir == "left" {
		pullAxis = -1.0
	} else if e.FishPullDir == "right" {
		pullAxis = 1.0
	}
	e.CounterSteerGood = false
	counterSteerStamMult := 1.0
	counterSteerTensionMult := 1.0
	if pullAxis != 0.0 {
		// Counter-steering OPPOSITE to fish pull direction turns the fish head back into your lane!
		if pullAxis*e.RodSteer <= -0.30 {
			e.CounterSteerGood = true
			counterSteerStamMult = 1.18
			counterSteerTensionMult = 0.88
			e.LateralDriftPosM = e.LateralDriftPosM * 0.90
		} else if pullAxis*e.RodSteer >= 0.30 {
			// Steering WITH the fish lets it bolt sideways into neighbor's lapak!
			counterSteerTensionMult = 1.12
			e.LateralDriftPosM += pullAxis * 1.45 * lateralSpeedMult * dtSec
		} else {
			e.LateralDriftPosM += pullAxis * 0.72 * lateralSpeedMult * dtSec
		}
	} else {
		e.LateralDriftPosM += e.RodSteer * 0.55 * dtSec
		e.LateralDriftPosM *= 0.94
	}
	e.LateralDriftPosM = clampFloat(e.LateralDriftPosM, -8.0, 8.0)
	e.TangleRisk = math.Abs(e.LateralDriftPosM) >= 5.6
	tangleEvent := false
	if e.TangleRisk {
		counterSteerTensionMult *= 1.16 // Crossing neighbor's line adds friction & shock risk
		if !e.TangleWarned {
			e.TangleWarned = true
			tangleEvent = true
		}
	} else if math.Abs(e.LateralDriftPosM) < 4.2 {
		e.TangleWarned = false
	}

	// Tarik-Ulur penalty: forcing fast reeling against an active fish_run / recovery_burst / heavy Babon spikes tension sharply!
	againstRunPenalty := 0.0
	if (e.FightPhase == PhaseRun || e.FightPhase == PhaseRecoveryBurst) && e.ReelRate > 0.65 && e.DragConfiguration > 0.58 {
		againstRunPenalty = (e.ReelRate - 0.52) * (e.DragConfiguration - 0.45) * 0.88 * math.Max(1.0, lineLoad)
	}

	reelStress := e.ReelRate * (0.28 + 0.32*e.DragConfiguration)
	rawTension := ((fishPull*e.DragConfiguration*1.15 + reelStress + againstRunPenalty) * angleShock * stretchCushion * counterSteerTensionMult) / math.Max(0.65, e.Gear.DragSmoothness)
	e.LineTension = clampFloat(e.LineTension*0.42+rawTension*0.58, 0.03, 1.35)

	// Distance & Stamina progression (Tarik-Ulur: Give Line on Run/RecoveryBurst, Lift on MudDive, Pump & Wind on PumpReel)
	if (e.FightPhase == PhaseRun || e.FightPhase == PhaseRecoveryBurst) && (e.LineTension > e.DragConfiguration*0.92 || e.ReelRate < 0.30) {
		// Fish strips line off the spinning reel spool -> drag clicker screams & drains burst stamina safely!
		pullSpeed := (1.4 + 2.2*e.Rolled.Profile.BurstStrength) * (1.05 - 0.55*e.DragConfiguration)
		e.LineOutSpeedMPS = round2(pullSpeed)
		e.FishDistanceM = math.Min(30.0, e.FishDistanceM+pullSpeed*dtSec)
		ulurBonus := 1.0
		if e.ReelRate <= 0.28 {
			ulurBonus = 1.22 // Releasing reel during fish_run tires fish faster with lower snap risk!
		}
		e.FishStamina = math.Max(0.0, e.FishStamina-(11.0+7.5*e.DragConfiguration)*ulurBonus*counterSteerStamMult*dtSec)
	} else if e.FightPhase == PhaseMudDive {
		// Heavy Lele holds bottom mud unless angler lifts rod angle (>= 56 deg)
		if e.RodAngleDeg >= 56.0 {
			liftGain := (0.9 + 0.025*(e.RodAngleDeg-56.0)) * rodLiftEfficiency * braidDirectBonus
			e.FishDistanceM = math.Max(1.1, e.FishDistanceM-liftGain*dtSec)
			e.FishStamina = math.Max(0.0, e.FishStamina-(13.5+6.0*e.DragConfiguration)*counterSteerStamMult*dtSec)
		} else {
			e.FishStamina = math.Max(0.0, e.FishStamina-5.5*dtSec)
		}
	} else {
		pumpBonus := 1.0 + math.Min(0.24, rodPumpVelocity*0.008)
		if e.RodAngleDeg >= 52.0 && e.RodAngleDeg <= 72.0 {
			pumpBonus += 0.10
		}
		reelSpeedMPS := e.ReelRate * (2.6 + 1.4*e.DragConfiguration) * (1.15 - 0.35*staminaRatio) * rodLiftEfficiency * braidDirectBonus * pumpBonus
		if e.ReelRate < 0.05 && staminaRatio > 0.3 {
			e.FishDistanceM = math.Min(28.0, e.FishDistanceM+0.35*dtSec)
		} else {
			e.FishDistanceM = math.Max(1.1, e.FishDistanceM-reelSpeedMPS*dtSec)
		}
		// Only drain fish stamina when angler is actively reeling or holding load; slack exhausted fish rests & recovers!
		if !(e.FightPhase == PhaseExhausted && e.ReelRate < 0.08) {
			staminaDrain := (7.5 + 12.5*e.ReelRate + 6.0*e.DragConfiguration) * pumpBonus * counterSteerStamMult * dtSec
			e.FishStamina = math.Max(0.0, e.FishStamina-staminaDrain)
		}
	}

	// Failure Check 1: ROD BLANK OVERLOAD SNAP ("Joran Patah")!
	// If player mounts heavy line (e.g. PE 2.0 / 30lb Fluoro) on a weak rod (e.g. starter 6.5kg) or forces a massive Babon
	// with high drag & tension, the strong line holds — transferring lethal bending stress directly into the weak rod blank!
	lineStrongerThanRod := lineCapKg > rodCapKg*1.12
	rodOverload := math.Max(0.0, rodLoad-1.08)
	mismatchFactor := 0.0
	if lineStrongerThanRod {
		mismatchFactor = (lineCapKg/rodCapKg - 1.0) * 0.75
	}
	rodForcePull := e.LineTension
	if lineStrongerThanRod {
		// Even if the strong line isn't near breaking, the weak rod feels the full force of fish weight * drag!
		rodForcePull = math.Max(rodForcePull, rodLoad*e.DragConfiguration*0.72+e.ReelRate*0.24)
	}
	if (rodOverload+mismatchFactor >= 0.32 || (e.Gear.DurabilityRatio > 0 && e.Gear.DurabilityRatio < 0.16)) &&
		(rodForcePull >= 0.76 || (angleShock > 1.1 && rodForcePull >= 0.64)) {
		stressRate := 0.65 + rodOverload*0.95 + mismatchFactor*0.85
		if e.ReelRate > 0.65 {
			stressRate *= 1.25
		}
		if e.Gear.DurabilityRatio > 0 && e.Gear.DurabilityRatio < 0.20 {
			stressRate *= 1.35
		}
		e.RodStressSec += dtSec * stressRate
	} else {
		e.RodStressSec = math.Max(0.0, e.RodStressSec-dtSec*0.70)
	}
	e.RodStressRatio = clamp01(e.RodStressSec / 1.10)
	if e.RodStressSec >= 1.10 {
		e.AIState = fishai.StateEscaping
		e.FightPhase = PhaseResolved
		e.ResultState = "rod_snapped"
		if lineStrongerThanRod {
			e.FailureReason = "rod_overload_mismatch"
		} else {
			e.FailureReason = "rod_worn_out"
		}
		return StepEvent{Type: "rod_snapped", PublicEvent: "rod_snapped"}
	}

	// Failure Check 2: Bawal razor-teeth bite-off on thin monofilament line under sustained high tension!
	if e.SpeciesID == "bawal" && e.FishWeightKg >= 4.2 && e.Gear.LineStretch >= 0.12 && e.LineTension >= 0.76 {
		e.BawalChewSec += dtSec
		if e.BawalChewSec >= 2.60 {
			e.LineTension = 1.0
			e.AIState = fishai.StateEscaping
			e.FightPhase = PhaseResolved
			e.ResultState = "line_snapped"
			e.FailureReason = "bawal_teeth_cut"
			return StepEvent{Type: "line_snapped", PublicEvent: "line_snapped"}
		}
	} else {
		e.BawalChewSec = math.Max(0.0, e.BawalChewSec-dtSec*0.40)
	}

	// Failure Check 3: Sustained over-tension snaps line
	if e.LineTension >= 0.98 {
		e.OverTensionSec += dtSec
		if e.OverTensionSec >= 0.42 {
			e.LineTension = 1.0
			e.AIState = fishai.StateEscaping
			e.FightPhase = PhaseResolved
			e.ResultState = "line_snapped"
			e.FailureReason = "line_overtension"
			return StepEvent{Type: "line_snapped", PublicEvent: "line_snapped"}
		}
	} else {
		e.OverTensionSec = math.Max(0.0, e.OverTensionSec-dtSec*1.5)
	}

	// Failure Check 4: Excessive slack or violent forced shock rips hook out (faster on foul-hooked skin/fin!)
	if e.LineTension < 0.10 {
		e.SlackSec += dtSec
		if e.SlackSec > 0.8 {
			e.HookIntegrity -= 0.22 * foulTearFactor * dtSec
		}
	} else {
		e.SlackSec = 0.0
	}
	if (e.FightPhase == PhaseRun || e.FightPhase == PhaseRecoveryBurst) && e.ReelRate > 0.80 && e.DragConfiguration > 0.75 {
		e.HookIntegrity -= (0.28 + 0.12*math.Max(0.0, lineLoad-1.0)) * foulTearFactor * dtSec
	}
	if e.HookIntegrity <= 0.0 {
		e.HookIntegrity = 0.0
		e.AIState = fishai.StateEscaping
		e.FightPhase = PhaseResolved
		e.ResultState = "escaped"
		if e.SlackSec > 0.5 {
			e.FailureReason = "hook_pulled_slack"
		} else {
			e.FailureReason = "hook_pulled_forced"
		}
		return StepEvent{Type: "escaped", PublicEvent: "fish_escaped"}
	}

	if tangleEvent {
		return StepEvent{Type: "neighbor_tangle", PublicEvent: "neighbor_tangle"}
	}
	if e.FightPhase != prevPhase {
		return StepEvent{Type: "phase_changed", PublicEvent: string(e.FightPhase)}
	}
	return StepEvent{Type: "fight_tick"}
}

// AttemptHook preserves backward compatibility using a deterministic timing evaluation.
func (e *Encounter) AttemptHook(now time.Time) (bool, string) {
	hooked, _, reason := e.AttemptHookWithRng(now, nil)
	return hooked, reason
}

// AttemptHookWithRng evaluates hook-setting timing, fish feeding posture, bait-to-hook exposure, and line angle
// to determine whether the hook slips, misses, lodges cleanly in the MOUTH, or foul-hooks BODY / TAIL / FIN / GILL / HEAD.
func (e *Encounter) AttemptHookWithRng(now time.Time, rng *mrand.Rand) (bool, rules.HookLocation, string) {
	if e.ResultState != "active" || !e.HookedAt.IsZero() {
		return false, rules.HookNone, "invalid_state"
	}

	roll := 0.35
	if rng != nil {
		roll = rng.Float64()
	}

	// Premature strike BEFORE fish actually bites:
	if now.Before(e.BiteAt) {
		// Strike triggered impulsively during a "Gesrek Senar" (false line rub)!
		if !e.FalseRubUntil.IsZero() && now.Before(e.FalseRubUntil) {
			if roll >= 0.48 {
				foulRegions := []rules.HookLocation{rules.HookBody, rules.HookTail, rules.HookFin}
				chosenLoc := foulRegions[int(roll*100)%len(foulRegions)]
				return e.engageHook(now, chosenLoc, "foul_hook_"+string(chosenLoc))
			}
			e.AIState = fishai.StateEscaping
			e.FightPhase = PhaseResolved
			e.ResultState = "missed_hook"
			return false, rules.HookNone, "false_rub_missed"
		}
		leadSec := e.BiteAt.Sub(now).Seconds()
		// If player jerks right while the fish is testing/brushing the bait (<= 0.45s before bite),
		// hook usually pulls free ("early_strike") or occasionally foul-snags pectoral fin / gill / head!
		if leadSec <= 0.45 && math.Abs(e.Rolled.ApproachAngleRad) > 0.32 && roll > 0.72 {
			foulRegions := []rules.HookLocation{rules.HookFin, rules.HookGill, rules.HookHead}
			chosenLoc := foulRegions[int(roll*100)%len(foulRegions)]
			return e.engageHook(now, chosenLoc, "foul_hook_"+string(chosenLoc))
		}
		e.AIState = fishai.StateEscaping
		e.FightPhase = PhaseResolved
		e.ResultState = "missed_hook"
		return false, rules.HookNone, "early_strike"
	}

	if now.After(e.BiteExpiresAt) {
		e.AIState = fishai.StateEscaping
		e.FightPhase = PhaseResolved
		e.ResultState = "missed_hook"
		return false, rules.HookNone, "late_strike"
	}

	// Normalized strike timing within bite window [0.0 .. 1.0]
	winDur := math.Max(0.25, e.BiteExpiresAt.Sub(e.BiteAt).Seconds())
	u := clamp01(now.Sub(e.BiteAt).Seconds() / winDur)

	// Oversized stiff dough burying the hook point can cause the hook to slip out of the fish's mouth
	hookExp := e.Gear.HookExposure
	if hookExp <= 0 {
		hookExp = 0.68
	}
	if hookExp < 0.32 && rng != nil && roll < 0.35 {
		e.AIState = fishai.StateEscaping
		e.FightPhase = PhaseResolved
		e.ResultState = "hook_slipped"
		return false, rules.HookNone, "hook_slipped_oversized_bait"
	}

	crossAngleFactor := clamp01(e.LateralDriftM / 6.5) + math.Abs(e.Rolled.ApproachAngleRad)*0.35

	// Case A: Clean strike within sweet-spot window [0.00 .. 0.68] -> clean MOUTH hook ("Sah Makan")
	if u <= 0.68 {
		if rng != nil && crossAngleFactor > 0.85 && roll > 0.94 {
			return e.engageHook(now, rules.HookGill, "foul_hook_gill")
		}
		return e.engageHook(now, rules.HookMouth, "hooked_mouth")
	}

	// Case B: Late reaction (0.68 .. 1.00] — fish is spitting bait & turning away (high miss/foul risk!)
	if rng != nil {
		if roll < 0.45 {
			e.AIState = fishai.StateEscaping
			e.FightPhase = PhaseResolved
			e.ResultState = "missed_hook"
			return false, rules.HookNone, "late_strike_spit"
		}
		if roll < 0.65 {
			return e.engageHook(now, rules.HookBody, "foul_hook_body")
		}
		if roll < 0.82 {
			return e.engageHook(now, rules.HookTail, "foul_hook_tail")
		}
		if roll < 0.94 {
			return e.engageHook(now, rules.HookFin, "foul_hook_fin")
		}
	}
	return e.engageHook(now, rules.HookMouth, "hooked_mouth")
}

func (e *Encounter) engageHook(now time.Time, loc rules.HookLocation, reason string) (bool, rules.HookLocation, string) {
	e.HookedAt = now
	e.HookLocation = loc
	e.AIState = fishai.StateHooked
	e.FightPhase = PhaseStrike
	e.LineTension = 0.42
	e.ReelRate = 0.35
	e.RunBurstTimer = 0.4
	if !loc.IsMouthValid() {
		e.HookIntegrity = 0.82 // Foul hook holds in skin/fin with lower structural integrity than jaw corner
	}
	return true, loc, reason
}

// ApplyReelInput validates and applies client REEL_ACTION; returns anomaly=true if client sent out-of-spec values.
func (e *Encounter) ApplyReelInput(reelRate, rodAngleDeg float64) (anomaly bool, err error) {
	return e.ApplyReelInputFull(reelRate, rodAngleDeg, e.RodSteer)
}

// ApplyReelInputFull validates reel rate, rod angle, and counter-steer axis (-1.0 left .. +1.0 right).
func (e *Encounter) ApplyReelInputFull(reelRate, rodAngleDeg, rodSteer float64) (anomaly bool, err error) {
	if math.IsNaN(reelRate) || math.IsInf(reelRate, 0) ||
		math.IsNaN(rodAngleDeg) || math.IsInf(rodAngleDeg, 0) ||
		math.IsNaN(rodSteer) || math.IsInf(rodSteer, 0) {
		return true, ErrInvalidActionValue
	}
	if reelRate < -0.05 || reelRate > 1.15 || rodAngleDeg < -10.0 || rodAngleDeg > 100.0 || math.Abs(rodSteer) > 1.15 {
		anomaly = true
	}
	e.ReelRate = clampFloat(reelRate, 0.0, 1.0)
	e.RodAngleDeg = clampFloat(rodAngleDeg, 10.0, 85.0)
	e.RodSteer = clampFloat(rodSteer, -1.0, 1.0)
	return anomaly, nil
}

// ApplyDragInput validates and applies client DRAG_UPDATE.
func (e *Encounter) ApplyDragInput(drag float64) (anomaly bool, err error) {
	if math.IsNaN(drag) || math.IsInf(drag, 0) {
		return true, ErrInvalidActionValue
	}
	if drag < 0.0 || drag > 1.10 {
		anomaly = true
	}
	e.DragConfiguration = clampFloat(drag, 0.10, 0.98)
	return anomaly, nil
}

type FinalizedCatch struct {
	EncounterID       string             `json:"encounter_id"`
	SpeciesID         string             `json:"species_id"`
	SpeciesName       string             `json:"species_name"`
	SizeTier          string             `json:"size_tier"`
	Rarity            string             `json:"rarity"`
	WeightKg          float64            `json:"weight_kg"`
	LengthCm          float64            `json:"length_cm"`
	HookLocation      rules.HookLocation `json:"hook_location"`
	HookLocationLabel string             `json:"hook_location_label"`
	IsValidCatch      bool               `json:"is_valid_catch"`
	ValidationStatus  string             `json:"validation_status"` // VALID_MOUTH_HOOK | INVALID_FOUL_HOOK | DISQUALIFIED
	RefereeNotes      string             `json:"referee_notes"`
	PenaltyApplied    rules.PenaltyType  `json:"penalty_applied,omitempty"`
	ReleasedAlive     bool               `json:"released_alive"`
	IsBabon           bool               `json:"is_babon"`
	IsJackpot         bool               `json:"is_jackpot"`
	HasJackpotRibbon  bool               `json:"has_jackpot_ribbon"`
	RibbonBonusGold   int64              `json:"ribbon_bonus_gold,omitempty"`
	IsTrophy          bool               `json:"is_trophy"`
	GoldAwarded       int64              `json:"gold_awarded"`
	XPAwarded         int                `json:"xp_awarded"`
	FightDurationMs   int                `json:"fight_duration_ms"`
}

func (e *Encounter) FinalizeLanding(now time.Time, vipActive bool) (*FinalizedCatch, error) {
	return e.FinalizeLandingWithRules(now, vipActive, rules.ForPond("pond_subang"), false, 0)
}

func (e *Encounter) FinalizeLandingWithRules(
	now time.Time,
	vipActive bool,
	pondRules rules.PondRules,
	isDisqualified bool,
	currentStrikes int,
) (*FinalizedCatch, error) {
	if e.ResultState != "active" || e.HookedAt.IsZero() {
		return nil, ErrFishNotHooked
	}
	if e.FishDistanceM > 2.65 {
		return nil, ErrFishTooFarToLand
	}

	if e.HookLocation == rules.HookNone {
		e.HookLocation = rules.HookMouth
	}

	e.FightDuration = now.Sub(e.HookedAt)
	e.AIState = fishai.StateLanded
	e.FightPhase = PhaseResolved

	verdict := pondRules.ValidateLandedCatch(e.HookLocation, isDisqualified, currentStrikes)
	if verdict.Violated {
		e.ResultState = "foul_hooked_" + string(e.HookLocation)
		return &FinalizedCatch{
			EncounterID:       e.EncounterID,
			SpeciesID:         e.Rolled.Profile.SpeciesID,
			SpeciesName:       e.Rolled.Profile.DisplayName,
			SizeTier:          e.Rolled.SizeTier,
			Rarity:            e.Rolled.Rarity,
			WeightKg:          e.Rolled.WeightKg,
			LengthCm:          e.Rolled.LengthCm,
			HookLocation:      e.HookLocation,
			HookLocationLabel: e.HookLocation.IndonesianLabel(),
			IsValidCatch:      false,
			ValidationStatus:  "INVALID_FOUL_HOOK",
			RefereeNotes:      verdict.Message,
			PenaltyApplied:    verdict.Penalty,
			ReleasedAlive:     true,
			IsBabon:           false,
			IsJackpot:         false,
			IsTrophy:          false,
			GoldAwarded:       0,
			XPAwarded:         0,
			FightDurationMs:   int(e.FightDuration.Milliseconds()),
		}, nil
	}

	e.ResultState = "landed"
	isBabon := pondRules.BabonThresholdKg > 0 && e.Rolled.WeightKg >= pondRules.BabonThresholdKg
	isJackpot := pondRules.JackpotThresholdKg > 0 && e.Rolled.WeightKg >= pondRules.JackpotThresholdKg
	isTrophy := e.Rolled.IsTrophy || isBabon || isJackpot

	gold := int64(math.Round(e.Rolled.WeightKg * e.Rolled.Profile.GoldPerKg))
	xp := e.Rolled.Profile.BaseXP + int(math.Round(e.Rolled.WeightKg*8.0))
	if isTrophy {
		gold = int64(math.Round(float64(gold) * 1.35))
		xp = int(math.Round(float64(xp) * 1.30))
	}
	if isJackpot && pondRules.JackpotBonusGold > 0 {
		gold += pondRules.JackpotBonusGold
	}
	var ribbonGold int64
	if e.Rolled.HasJackpotRibbon {
		ribbonGold = e.Rolled.RibbonBonusGold
		if ribbonGold <= 0 {
			ribbonGold = 250
		}
		gold += ribbonGold
	}
	if vipActive {
		gold = int64(math.Round(float64(gold) * 1.15))
		xp = int(math.Round(float64(xp) * 1.15))
	}

	notes := "SAH MAKAN DI MULUT — Ditimbang resmi oleh Panitia & dilepas kembali ke kolam."
	if e.Rolled.HasJackpotRibbon {
		notes = "IKAN BERPITA JACKPOT PANITIA SAH DI MULUT! Bonus Pita +" + "250 Gold cair & ikan dilepas kembali!"
	} else if isJackpot {
		notes = "JACKPOT INDUKAN SAH DI MULUT! Hadiah Jackpot cair & ikan dilepas kembali!"
	} else if isBabon {
		notes = "BABON SAH DI MULUT! Masuk klasemen Indukan Terberat & dilepas kembali!"
	}

	return &FinalizedCatch{
		EncounterID:       e.EncounterID,
		SpeciesID:         e.Rolled.Profile.SpeciesID,
		SpeciesName:       e.Rolled.Profile.DisplayName,
		SizeTier:          e.Rolled.SizeTier,
		Rarity:            e.Rolled.Rarity,
		WeightKg:          e.Rolled.WeightKg,
		LengthCm:          e.Rolled.LengthCm,
		HookLocation:      e.HookLocation,
		HookLocationLabel: e.HookLocation.IndonesianLabel(),
		IsValidCatch:      true,
		ValidationStatus:  "VALID_MOUTH_HOOK",
		RefereeNotes:      notes,
		ReleasedAlive:     pondRules.MandatoryCatchRelease,
		IsBabon:           isBabon,
		IsJackpot:         isJackpot,
		HasJackpotRibbon:  e.Rolled.HasJackpotRibbon,
		RibbonBonusGold:   ribbonGold,
		IsTrophy:          isTrophy,
		GoldAwarded:       gold,
		XPAwarded:         xp,
		FightDurationMs:   int(e.FightDuration.Milliseconds()),
	}, nil
}

// ClientFightSnapshot exposes safe fight telemetry to the active angler without leaking hidden fish weight before weighing.
func (e *Encounter) ClientFightSnapshot() map[string]any {
	hint := "pompa_gulung"
	switch {
	case e.RodStressRatio >= 0.42:
		hint = "joran_hampir_patah"
	case e.FightPhase == PhaseRun || e.FightPhase == PhaseRecoveryBurst:
		hint = "ulur_senar"
	case e.FightPhase == PhaseMudDive:
		hint = "angkat_joran"
	case e.FightPhase == PhaseNettable:
		hint = "serok_sekarang"
	case e.FightPhase == PhaseExhausted:
		hint = "gulung_pelan"
	}
	hsVal := 0.0
	if e.HeadshakePulse {
		hsVal = 0.85
	}
	pullDir := e.FishPullDir
	if pullDir == "" {
		pullDir = "center"
	}
	pullAxis := 0.0
	if pullDir == "left" {
		pullAxis = -1.0
	} else if pullDir == "right" {
		pullAxis = 1.0
	}
	return map[string]any{
		"encounter_id":        e.EncounterID,
		"tension":             round2(math.Min(1.0, e.LineTension)),
		"stamina_ratio":       round2(clamp01(e.FishStamina / math.Max(1.0, e.MaxStamina))),
		"distance_m":          round2(e.FishDistanceM),
		"rod_angle":           round2(e.RodAngleDeg),
		"rod_steer":           round2(e.RodSteer),
		"drag":                round2(e.DragConfiguration),
		"hook_integrity":      round2(clamp01(e.HookIntegrity)),
		"hook_location":       string(e.HookLocation),
		"foul_hooked":         !e.HookLocation.IsMouthValid() && e.HookLocation != rules.HookNone,
		"size_tier":           e.Rolled.SizeTier,
		"phase":               e.FightPhase,
		"line_out_speed":      e.LineOutSpeedMPS,
		"line_out_speed_mps":  e.LineOutSpeedMPS,
		"rod_load":            round2(e.RodLoadRatio),
		"rod_load_ratio":      round2(e.RodLoadRatio),
		"rod_stress_ratio":    round2(e.RodStressRatio),
		"headshake":           e.HeadshakePulse,
		"headshake_pulse":     hsVal,
		"fish_pull_dir":       pullDir,
		"fish_pull_axis":      pullAxis,
		"counter_steer_good":  e.CounterSteerGood,
		"tangle_risk":         e.TangleRisk,
		"lateral_drift_m":     round2(e.LateralDriftPosM),
		"has_jackpot_ribbon":  e.Rolled.HasJackpotRibbon,
		"rig_type":            e.Rolled.RigType,
		"tackle_hint":         hint,
		"can_land":            e.FishDistanceM <= 2.6,
	}
}

func clamp01(v float64) float64 {
	return clampFloat(v, 0.0, 1.0)
}

func clampFloat(v, lo, hi float64) float64 {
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
