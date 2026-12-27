package fishing_test

import (
	mrand "math/rand"
	"testing"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/fishai"
	"galatama/backend/internal/fishing"
	"galatama/backend/internal/inventory"
)

func TestSpeciesTasteMatrixTotalRefusalAndRightSkewedSizes(t *testing.T) {
	catalog := database.DefaultBaitIngredients()

	// 1. Lele Amis specialist recipe: loves Lele, deters Ikan Mas
	leleProf, err := inventory.EvaluateBaitRecipe(catalog, map[string]int{
		"ing_pelet_halus":     2,
		"ing_tepung_pengikat": 1,
		"ing_essen_lele":      1,
		"ing_cacing_kalung":   1,
	}, 0.48, 0.60, "medium")
	if err != nil {
		t.Fatalf("evaluate lele recipe: %v", err)
	}
	if leleProf.QualityTier != "specialized" || leleProf.SpeciesAffinity["lele_master"] < 1.38 {
		t.Fatalf("expected specialized lele recipe with high lele affinity, got %+v", leleProf)
	}
	if leleProf.SpeciesAffinity["ikan_mas"] >= 0.80 {
		t.Fatalf("expected raw meat/amis lele recipe to deter Ikan Mas (<0.80), got %.2f", leleProf.SpeciesAffinity["ikan_mas"])
	}

	// 2. Patin Santan sweet/creamy recipe: loves Patin, Lele strongly dislikes it!
	patinProf, err := inventory.EvaluateBaitRecipe(catalog, map[string]int{
		"ing_roti_santan":     2,
		"ing_tepung_pengikat": 1,
		"ing_vanili_wangi":    1,
		"ing_jagung_manis":    1,
	}, 0.52, 0.54, "medium")
	if err != nil {
		t.Fatalf("evaluate patin recipe: %v", err)
	}
	if patinProf.SpeciesAffinity["patin"] < 1.40 || patinProf.SpeciesAffinity["lele_master"] > 0.50 {
		t.Fatalf("expected patin>=1.40 and lele<=0.50 on creamy sweet bait, got patin=%.2f lele=%.2f",
			patinProf.SpeciesAffinity["patin"], patinProf.SpeciesAffinity["lele_master"])
	}

	// 3. Bawal Kacang Mede recipe: high Bawal affinity
	bawalProf, err := inventory.EvaluateBaitRecipe(catalog, map[string]int{
		"ing_pelet_halus":     2,
		"ing_tepung_pengikat": 1,
		"ing_kacang_mede":     2,
	}, 0.46, 0.66, "medium")
	if err != nil {
		t.Fatalf("evaluate bawal recipe: %v", err)
	}
	if bawalProf.SpeciesAffinity["bawal"] < 1.45 {
		t.Fatalf("expected bawal affinity >= 1.45 with Kacang Mede, got %.2f", bawalProf.SpeciesAffinity["bawal"])
	}

	// 4. Overdosed / ruined bait -> poor quality, high refusal rate, and real total-refusal ("zonk") outcomes!
	ruinedProf, err := inventory.EvaluateBaitRecipe(catalog, map[string]int{
		"ing_essen_lele": 4,
	}, 0.50, 0.50, "medium")
	if err != nil {
		t.Fatalf("evaluate ruined recipe: %v", err)
	}
	if ruinedProf.QualityTier != "poor" || ruinedProf.RejectionChance < 0.80 {
		t.Fatalf("expected ruined overdosed bait to be poor with rejection>=0.80, got %+v", ruinedProf)
	}

	rng := mrand.New(mrand.NewSource(2026))
	totalRefusals := 0
	for i := 0; i < 40; i++ {
		r := fishai.RollEncounterForZone(rng, fishai.EncounterRollContext{
			PondID:          "pond_jakarta_lele",
			Weather:         "clear",
			Zone:            fishai.ZoneMidDistance,
			BaitAffinity:    ruinedProf.SpeciesAffinity,
			BaitQualityTier: ruinedProf.QualityTier,
			RejectionChance: ruinedProf.RejectionChance,
			DelayScale:      1.0,
		})
		if r.RefuseCompletely {
			totalRefusals++
		}
	}
	if totalRefusals < 18 {
		t.Fatalf("expected ruined bait to cause frequent total fish refusals (>=18/40), got %d/40", totalRefusals)
	}

	// Verify Encounter.Step immediately resolves total refusal ("rejected_bait") without ever granting a bite!
	now := time.Now()
	cast := fishing.CastValidation{BobberX: 0, BobberZ: 4.0, DistanceM: 10.0, Power: 0.5, Zone: fishai.ZoneMidDistance}
	refusedRoll := fishai.RolledFish{
		Profile:          fishai.GalatamaSpeciesCatalog[2],
		WeightKg:         2.4,
		SizeTier:         "small",
		BiteDelaySec:     1.0,
		BiteWindowSec:    2.0,
		RejectFirstPass:  true,
		RefuseCompletely: true,
	}
	encRefuse := fishing.NewEncounter("p_zonk", 5, cast, fishing.GearStats{MaxTensionKg: 6.0, WaterStabilitySec: 50.0}, refusedRoll, now)
	ev := encRefuse.Step(now.Add(880*time.Millisecond), 0.1, rng)
	if ev.Cue != "fish_rejected_bait_empty" || encRefuse.ResultState != "rejected_bait" {
		t.Fatalf("expected total refusal to end cast as rejected_bait without bite, got ev=%+v state=%s", ev, encRefuse.ResultState)
	}

	// 5. Right-skewed ecological size curve: majority of baseline rolls must be small/medium ikan rame!
	rameCount := 0
	for i := 0; i < 200; i++ {
		r := fishai.RollEncounterForZone(rng, fishai.EncounterRollContext{
			PondID:          "pond_subang",
			Weather:         "clear",
			Zone:            fishai.ZoneMidDistance,
			BaitAffinity:    map[string]float64{"ikan_mas": 1.05, "lele_master": 1.05},
			BaitQualityTier: "average",
			DelayScale:      1.0,
		})
		if r.SizeTier == "small" || r.SizeTier == "medium" {
			rameCount++
		}
	}
	if rameCount < 110 {
		t.Fatalf("expected right-skewed distribution with >=55%% small/medium ikan rame, got %d/200", rameCount)
	}
}

func TestBabonForceReelSnapsUndersizedLine(t *testing.T) {
	rng := mrand.New(mrand.NewSource(77))
	now := time.Now()
	cast := fishing.CastValidation{BobberX: 0, BobberZ: 6.0, DistanceM: 14.0, Power: 0.65, Zone: fishai.ZoneMidDistance}
	starterGear := fishing.GearStats{
		RodID:          "rod_bamboo_starter",
		MaxTensionKg:   5.8,
		LinePowerKg:    5.8,
		RodPowerKg:     6.5,
		DragSmoothness: 0.72,
		LineStretch:    0.14,
		HookExposure:   0.70,
	}
	babon := fishai.RolledFish{
		Profile:       fishai.GalatamaSpeciesCatalog[2], // Lele Sangkuriang
		WeightKg:      10.5,
		SizeTier:      "rare_trophy",
		BiteDelaySec:  1.0,
		BiteWindowSec: 2.0,
	}

	enc := fishing.NewEncounter("p_greedy", 10, cast, starterGear, babon, now)
	bt := now.Add(1100 * time.Millisecond)
	_, _, _ = enc.AttemptHookWithRng(bt, rng)
	enc.FightPhase = fishing.PhaseRun
	enc.RunBurstTimer = 4.0
	_, _ = enc.ApplyDragInput(0.84)
	_, _ = enc.ApplyReelInput(0.95, 52.0)

	snapped := false
	for i := 1; i <= 20; i++ {
		ev := enc.Step(bt.Add(time.Duration(i*100)*time.Millisecond), 0.1, rng)
		if ev.Type == "line_snapped" {
			snapped = true
			break
		}
	}
	if !snapped || enc.ResultState != "line_snapped" || enc.FailureReason != "line_overtension" {
		t.Fatalf("expected greedy force-reeling 10.5kg Babon on 5.8kg line to snap line (line_overtension), got state=%s reason=%s tension=%.2f",
			enc.ResultState, enc.FailureReason, enc.LineTension)
	}
}

func TestStrongLineOnWeakRodSnapsRodBlank(t *testing.T) {
	rng := mrand.New(mrand.NewSource(88))
	now := time.Now()
	cast := fishing.CastValidation{BobberX: 0, BobberZ: 6.0, DistanceM: 14.0, Power: 0.65, Zone: fishai.ZoneMidDistance}
	mismatchedGear := fishing.GearStats{
		RodID:           "rod_bamboo_starter",
		MaxTensionKg:    6.5,
		LinePowerKg:     17.0, // Strong 30lb Fluorocarbon line!
		RodPowerKg:      6.5,  // Weak starter rod!
		DragSmoothness:  0.88,
		LineStretch:     0.07,
		DurabilityRatio: 0.90,
		HookExposure:    0.70,
	}
	balancedHeavyGear := fishing.GearStats{
		RodID:           "rod_titan_babon",
		MaxTensionKg:    17.0,
		LinePowerKg:     17.0,
		RodPowerKg:      17.5, // Properly matched Titan Babon Rod!
		DragSmoothness:  0.94,
		LineStretch:     0.07,
		DurabilityRatio: 1.00,
		HookExposure:    0.70,
	}
	babon := fishai.RolledFish{
		Profile:       fishai.GalatamaSpeciesCatalog[2],
		WeightKg:      10.8,
		SizeTier:      "rare_trophy",
		BiteDelaySec:  1.0,
		BiteWindowSec: 2.0,
	}

	eWeakRod := fishing.NewEncounter("p_mismatch", 12, cast, mismatchedGear, babon, now)
	eStrongRod := fishing.NewEncounter("p_balanced", 13, cast, balancedHeavyGear, babon, now)
	bt := now.Add(1100 * time.Millisecond)
	_, _, _ = eWeakRod.AttemptHookWithRng(bt, rng)
	_, _, _ = eStrongRod.AttemptHookWithRng(bt, rng)

	_, _ = eWeakRod.ApplyDragInput(0.86)
	_, _ = eWeakRod.ApplyReelInput(0.88, 56.0)
	_, _ = eStrongRod.ApplyDragInput(0.86)
	_, _ = eStrongRod.ApplyReelInput(0.88, 56.0)

	rodSnapped := false
	for i := 1; i <= 25; i++ {
		ts := bt.Add(time.Duration(i*100) * time.Millisecond)
		evW := eWeakRod.Step(ts, 0.1, rng)
		_ = eStrongRod.Step(ts, 0.1, rng)
		if evW.Type == "rod_snapped" {
			rodSnapped = true
			break
		}
	}
	if !rodSnapped || eWeakRod.FailureReason != "rod_overload_mismatch" {
		t.Fatalf("expected strong 17kg line on weak 6.5kg rod fighting 10.8kg Babon to snap rod blank (rod_overload_mismatch), got state=%s reason=%s stress=%.2f",
			eWeakRod.ResultState, eWeakRod.FailureReason, eWeakRod.RodStressRatio)
	}
	if eStrongRod.ResultState == "rod_snapped" {
		t.Fatalf("properly matched 17.5kg Titan rod should NOT snap on 10.8kg fish!")
	}
}

func TestSpeciesFightSignaturesBawalTeethAndCarpBankSurge(t *testing.T) {
	rng := mrand.New(mrand.NewSource(303))
	now := time.Now()
	cast := fishing.CastValidation{BobberX: 0, BobberZ: 5.0, DistanceM: 12.0, Power: 0.55, Zone: fishai.ZoneMidDistance}

	// 1. Bawal razor teeth chew through thin monofilament line under sustained tension!
	monoGear := fishing.GearStats{
		RodID:          "rod_carbon_subang",
		MaxTensionKg:   9.0,
		LinePowerKg:    9.0,
		RodPowerKg:     11.5,
		DragSmoothness: 0.85,
		LineStretch:    0.14, // Thin Monofilament!
		HookExposure:   0.70,
	}
	bawal := fishai.RolledFish{
		Profile:       fishai.GalatamaSpeciesCatalog[1], // Bawal
		WeightKg:      6.2,
		SizeTier:      "babon",
		BiteDelaySec:  1.0,
		BiteWindowSec: 2.0,
	}
	eBawal := fishing.NewEncounter("p_bawal", 8, cast, monoGear, bawal, now)
	bt := now.Add(1100 * time.Millisecond)
	_, _, _ = eBawal.AttemptHookWithRng(bt, rng)
	eBawal.FightPhase = fishing.PhasePumpReel
	eBawal.RunBurstTimer = 6.0
	_, _ = eBawal.ApplyDragInput(0.60)
	_, _ = eBawal.ApplyReelInput(0.62, 50.0)

	teethCut := false
	for i := 1; i <= 40; i++ {
		eBawal.FightPhase = fishing.PhasePumpReel
		eBawal.RunBurstTimer = 6.0
		eBawal.LineTension = 0.86 // Sustained firm tension in [0.76..0.95) below overtension snap so Bawal razor teeth saw through thin mono!
		ev := eBawal.Step(bt.Add(time.Duration(i*100)*time.Millisecond), 0.1, rng)
		if ev.Type == "line_snapped" && eBawal.FailureReason == "bawal_teeth_cut" {
			teethCut = true
			break
		}
	}
	if !teethCut {
		t.Fatalf("expected big Bawal on thin mono under sustained high tension to trigger bawal_teeth_cut, got state=%s reason=%s",
			eBawal.ResultState, eBawal.FailureReason)
	}

	// 2. Ikan Mas Babon last-minute Bank Panic Surge near landing net!
	carp := fishai.RolledFish{
		Profile:       fishai.GalatamaSpeciesCatalog[4], // Ikan Mas Babon
		WeightKg:      6.8,
		SizeTier:      "large",
		BiteDelaySec:  1.0,
		BiteWindowSec: 2.0,
	}
	eCarp := fishing.NewEncounter("p_carp", 9, cast, fishing.GearStats{
		RodID:          "rod_carbon_subang",
		MaxTensionKg:   11.5,
		LinePowerKg:    11.8,
		RodPowerKg:     11.5,
		DragSmoothness: 0.88,
		LineStretch:    0.02,
	}, carp, now)
	_, _, _ = eCarp.AttemptHookWithRng(bt, rng)
	eCarp.FishDistanceM = 3.6
	eCarp.FightPhase = fishing.PhasePumpReel
	eCarp.RunBurstTimer = 2.0
	_, _ = eCarp.ApplyDragInput(0.50)
	_, _ = eCarp.ApplyReelInput(0.55, 50.0)

	evCarp := eCarp.Step(bt.Add(100*time.Millisecond), 0.1, rng)
	if !eCarp.BankSurgeDone || eCarp.FightPhase != fishing.PhaseRun || evCarp.Type != "phase_changed" {
		t.Fatalf("expected Ikan Mas Babon near 3.6m bank to trigger BankSurge PhaseRun, got surge=%v phase=%s ev=%+v",
			eCarp.BankSurgeDone, eCarp.FightPhase, evCarp)
	}
}
