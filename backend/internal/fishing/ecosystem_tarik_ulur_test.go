package fishing_test

import (
	mrand "math/rand"
	"testing"
	"time"

	"galatama/backend/internal/fishai"
	"galatama/backend/internal/fishing"
	"galatama/backend/internal/rules"
)

func TestPondHotspotsScentPlumeAndWeatherDrift(t *testing.T) {
	rng := mrand.New(mrand.NewSource(77))
	hs := fishai.NewDefaultPondHotspots(rng)
	if len(hs) < 4 {
		t.Fatalf("expected at least 4 pond hotspots, got %d", len(hs))
	}

	// Direct cast onto hotspot #0 vs blind cast far from all hotspots
	hitProx, _ := fishai.EvaluateHotspotProximity(hs, hs[0].X, hs[0].Z, 0.55, "medium")
	if hitProx < 0.75 {
		t.Fatalf("expected strong hotspot proximity >= 0.75 on direct hit, got %.2f", hitProx)
	}

	// Average bite delay over 40 rolls: hotspot + nitik scent plume must bite significantly faster than blind off-spot water
	var hitSum, blindSum float64
	for i := 0; i < 40; i++ {
		rHit := fishai.RollEncounterForZone(rng, fishai.EncounterRollContext{
			PondID:           "pond_jakarta_lele",
			Weather:          "clear",
			WaterTempC:       28.8,
			Zone:             fishai.ZoneMidDistance,
			HotspotProximity: 0.90,
			ScentPlume:       0.80,
			AromaLabel:       "Gurih Manis",
			PreferredAroma:   "Gurih Manis",
			DelayScale:       1.0,
		})
		rBlind := fishai.RollEncounterForZone(rng, fishai.EncounterRollContext{
			PondID:           "pond_jakarta_lele",
			Weather:          "clear",
			WaterTempC:       28.8,
			Zone:             fishai.ZoneMidDistance,
			HotspotProximity: 0.0,
			ScentPlume:       0.0,
			LineVisibility:   0.50,
			HeavySplashSpook: true,
			DelayScale:       1.0,
		})
		hitSum += rHit.BiteDelaySec
		blindSum += rBlind.BiteDelaySec
	}
	if hitSum >= blindSum*0.55 {
		t.Fatalf("expected hotspot+nitik casts (avg %.2fs) to bite more than 45%% faster than blind spooked casts (avg %.2fs)", hitSum/40, blindSum/40)
	}

	x0 := hs[2].X
	fishai.StepPondHotspots(hs, "light_rain", 3.0, rng)
	if hs[2].X == x0 {
		t.Fatalf("expected roaming palung hotspot to drift dynamically")
	}
}

func TestFalseLineRubGesrekSenarAndTarikUlurMudDivePhysics(t *testing.T) {
	rng := mrand.New(mrand.NewSource(1234))
	now := time.Now()
	cast := fishing.CastValidation{BobberX: 0, BobberZ: 4.5, DistanceM: 12.5, Power: 0.55, Zone: fishai.ZoneMidDistance}
	gear := fishing.GearStats{
		RodID:          "rod_bamboo_starter",
		MaxTensionKg:   6.0,
		RodPowerKg:     6.5,
		DragSmoothness: 0.78,
		LineStretch:    0.14,
		HookExposure:   0.68,
	}
	rolled := fishai.RolledFish{
		Profile:       fishai.GalatamaSpeciesCatalog[2], // Lele Galatama Sangkuriang
		WeightKg:      7.4,
		SizeTier:      "babon",
		BiteDelaySec:  2.0,
		BiteWindowSec: 2.2,
		HasFalseRub:   true,
	}

	// 1. Verify "Gesrek Senar" (false_line_rub) cue & foul-hook penalty on impatient strike
	enc := fishing.NewEncounter("p1", 12, cast, gear, rolled, now)
	ev := enc.Step(now.Add(1420*time.Millisecond), 0.1, rng) // progress = 0.71 in [0.66..0.82)
	if ev.Cue != "false_line_rub" {
		t.Fatalf("expected false_line_rub cue during pre-bite investigation, got %+v", ev)
	}
	fixedRng := mrand.New(mrand.NewSource(9))
	for i := 0; i < 15; i++ {
		eTry := fishing.NewEncounter("p1", 12, cast, gear, rolled, now)
		_ = eTry.Step(now.Add(1420*time.Millisecond), 0.1, fixedRng)
		hooked, loc, _ := eTry.AttemptHookWithRng(now.Add(1500*time.Millisecond), fixedRng)
		if hooked && loc == rules.HookMouth {
			t.Fatalf("impatient strike during false_line_rub must NEVER count as valid mouth hook!")
		}
	}

	// 2. Verify Tarik-Ulur on PhaseRun: releasing reel ("Ulur Senar") yields safer tension + spool line-out vs greedy force-reeling
	eGive := fishing.NewEncounter("p1", 12, cast, gear, rolled, now)
	eForce := fishing.NewEncounter("p1", 12, cast, gear, rolled, now)
	biteTime := now.Add(2100 * time.Millisecond)
	_, _, _ = eGive.AttemptHookWithRng(biteTime, rng)
	_, _, _ = eForce.AttemptHookWithRng(biteTime, rng)

	eGive.FightPhase = fishing.PhaseRun
	eGive.RunBurstTimer = 1.5
	_, _ = eGive.ApplyDragInput(0.75)
	_, _ = eGive.ApplyReelInput(0.10, 54.0) // Smart Ulur Senar!

	eForce.FightPhase = fishing.PhaseRun
	eForce.RunBurstTimer = 1.5
	_, _ = eForce.ApplyDragInput(0.75)
	_, _ = eForce.ApplyReelInput(0.95, 54.0) // Greedy force-reeling against burst run!

	_ = eGive.Step(biteTime.Add(100*time.Millisecond), 0.1, rng)
	_ = eForce.Step(biteTime.Add(100*time.Millisecond), 0.1, rng)

	if eGive.LineTension >= eForce.LineTension {
		t.Fatalf("expected Ulur Senar tension (%.2f) < force-reel tension (%.2f)", eGive.LineTension, eForce.LineTension)
	}
	if eGive.LineOutSpeedMPS <= 0 {
		t.Fatalf("expected positive spool line-out speed during Ulur Senar drag peel, got %.2f", eGive.LineOutSpeedMPS)
	}

	// 3. Verify Lele Babon Mud-Dive ("Ngebor Lumpur"): lifting rod high (66 deg) gains distance while flat rod (28 deg) stalls
	eLift := fishing.NewEncounter("p1", 12, cast, gear, rolled, now)
	_, _, _ = eLift.AttemptHookWithRng(biteTime, rng)
	eLift.FightPhase = fishing.PhaseMudDive
	eLift.RunBurstTimer = 1.2
	startDist := eLift.FishDistanceM
	_, _ = eLift.ApplyReelInput(0.50, 66.0)
	_ = eLift.Step(biteTime.Add(100*time.Millisecond), 0.1, rng)
	if eLift.FishDistanceM >= startDist {
		t.Fatalf("expected high rod lift (66 deg) to pull Babon out of mud dive (%.2f -> %.2f)", startDist, eLift.FishDistanceM)
	}
}

func TestSpeciesAllometricGrowthAndFishRecoveryBurst(t *testing.T) {
	// 1. Verify each species has distinct realistic allometric growth parameters
	exps := make(map[string]float64)
	for _, sp := range fishai.GalatamaSpeciesCatalog {
		if sp.LengthExponent <= 0.25 || sp.LengthExponent >= 0.45 {
			t.Fatalf("species %s has invalid allometric exponent %.3f", sp.SpeciesID, sp.LengthExponent)
		}
		exps[sp.SpeciesID] = sp.LengthExponent
	}
	if exps["lele_master"] <= exps["bawal"] {
		t.Fatalf("expected elongated Lele exponent (%.2f) > deep-bodied Bawal exponent (%.2f)", exps["lele_master"], exps["bawal"])
	}

	// 2. Verify tired fish recovers stamina when angler gives slack and can trigger recovery_burst
	rng := mrand.New(mrand.NewSource(42))
	now := time.Now()
	cast := fishing.CastValidation{BobberX: 0, BobberZ: 5.0, DistanceM: 10.0, Power: 0.5, Zone: fishai.ZoneMidDistance}
	gear := fishing.GearStats{
		RodID:           "rod_carbon_subang",
		MaxTensionKg:    11.5,
		RodPowerKg:      11.5,
		DragSmoothness:  0.84,
		LineStretch:     0.07,
		DurabilityRatio: 0.20, // Low durability test
		HookExposure:    0.70,
	}
	rolled := fishai.RolledFish{
		Profile:       fishai.GalatamaSpeciesCatalog[3], // Patin
		WeightKg:      6.2,
		SizeTier:      "large",
		BiteDelaySec:  1.0,
		BiteWindowSec: 2.0,
	}
	enc := fishing.NewEncounter("p2", 8, cast, gear, rolled, now)
	biteTime := now.Add(1100 * time.Millisecond)
	_, _, _ = enc.AttemptHookWithRng(biteTime, rng)
	enc.FishStamina = enc.MaxStamina * 0.14
	enc.FishDistanceM = 6.0
	_, _ = enc.ApplyReelInput(0.0, 45.0) // Stop reeling -> slack recovery

	staminaBefore := enc.FishStamina
	sawRecoveryOrBurst := false
	for i := 1; i <= 15; i++ {
		_ = enc.Step(biteTime.Add(time.Duration(i*100)*time.Millisecond), 0.1, rng)
		if enc.FishStamina > staminaBefore || enc.FightPhase == fishing.PhaseRecoveryBurst {
			sawRecoveryOrBurst = true
			break
		}
	}
	if !sawRecoveryOrBurst {
		t.Fatalf("expected exhausted fish with slack line to recover stamina or trigger recovery_burst (stam %.2f -> %.2f, phase=%s)", staminaBefore, enc.FishStamina, enc.FightPhase)
	}
}

func TestCounterSteerAndNeighborTanglePhysics(t *testing.T) {
	rng := mrand.New(mrand.NewSource(99))
	now := time.Now()
	cast := fishing.CastValidation{BobberX: 0, BobberZ: 5.0, DistanceM: 12.0, Power: 0.55, Zone: fishai.ZoneMidDistance}
	gear := fishing.GearStats{
		RodID:          "rod_carbon_subang",
		MaxTensionKg:   11.5,
		RodPowerKg:     11.5,
		DragSmoothness: 0.84,
		LineStretch:    0.07,
		HookExposure:   0.70,
	}
	rolled := fishai.RolledFish{
		Profile:       fishai.GalatamaSpeciesCatalog[2],
		WeightKg:      6.5,
		SizeTier:      "babon",
		BiteStyle:     "catfish_slide",
		BiteDelaySec:  1.0,
		BiteWindowSec: 2.0,
	}
	eGood := fishing.NewEncounter("p1", 10, cast, gear, rolled, now)
	eBad := fishing.NewEncounter("p2", 11, cast, gear, rolled, now)
	bt := now.Add(1100 * time.Millisecond)
	_, _, _ = eGood.AttemptHookWithRng(bt, rng)
	_, _, _ = eBad.AttemptHookWithRng(bt, rng)

	// Fish pulls LEFT -> counter-steering RIGHT (+0.85) must reduce tension and drain stamina faster than steering LEFT (-0.85)
	eGood.FightPhase = fishing.PhaseRun
	eGood.RunBurstTimer = 5.0
	eGood.FishPullDir = "left"
	_, _ = eGood.ApplyReelInputFull(0.65, 55.0, 0.85) // Counter-steer right!

	eBad.FightPhase = fishing.PhaseRun
	eBad.RunBurstTimer = 5.0
	eBad.FishPullDir = "left"
	_, _ = eBad.ApplyReelInputFull(0.65, 55.0, -0.85) // Wrong steer left -> lets fish bolt into neighbor lapak!

	sawTangle := false
	for i := 1; i <= 45; i++ {
		ts := bt.Add(time.Duration(i*100) * time.Millisecond)
		_ = eGood.Step(ts, 0.1, rng)
		evBad := eBad.Step(ts, 0.1, rng)
		if evBad.Type == "neighbor_tangle" || eBad.TangleRisk {
			sawTangle = true
		}
	}
	if !eGood.CounterSteerGood {
		t.Fatalf("expected CounterSteerGood=true when steering opposite to left pull")
	}
	if eGood.FishStamina >= eBad.FishStamina {
		t.Fatalf("expected counter-steered fish stamina (%.2f) < wrong-steered fish stamina (%.2f)", eGood.FishStamina, eBad.FishStamina)
	}
	if !sawTangle {
		t.Fatalf("expected neighbor_tangle risk when steering with sideways fish pull")
	}
}
