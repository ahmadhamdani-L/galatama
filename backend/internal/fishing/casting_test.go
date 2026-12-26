package fishing

import (
	"errors"
	"math/rand"
	"testing"

	"galatama/backend/internal/fishai"
	"galatama/backend/internal/player"
)

func TestCastingDistanceShortMediumLongWindAndGear(t *testing.T) {
	stTf, ok := player.StationTransform(12)
	if !ok {
		t.Fatal("invalid station 12")
	}
	starterGear := GearStats{
		RodID:           "rod_bamboo_starter",
		CastDistanceM:   20.0,
		DragSmoothness:  0.75,
		LineAeroFactor:  1.00,
		BaitWeightRatio: 1.00,
		DurabilityRatio: 1.00,
		PlayerLevel:     1,
	}

	// 1. Short Cast (20% power) -> Near-Shore Zone
	shortCast, err := ValidateAndComputeCastWithEnv(CastInput{
		StationID: 12, StationTf: stTf, Power: 0.20, DirX: 0.0, DirZ: 1.0, ReleaseAngleDeg: 42.0, Gear: starterGear,
	})
	if err != nil {
		t.Fatalf("short cast err: %v", err)
	}
	if shortCast.Zone != fishai.ZoneNearShore {
		t.Fatalf("expected short cast in %s, got %s (dist=%.2fm)", fishai.ZoneNearShore, shortCast.Zone, shortCast.DistanceM)
	}

	// 2. Medium Cast (50% power) -> Mid-Distance Zone
	midCast, err := ValidateAndComputeCastWithEnv(CastInput{
		StationID: 12, StationTf: stTf, Power: 0.50, DirX: 0.0, DirZ: 1.0, ReleaseAngleDeg: 42.0, Gear: starterGear,
	})
	if err != nil {
		t.Fatalf("mid cast err: %v", err)
	}
	if midCast.Zone != fishai.ZoneMidDistance || midCast.DistanceM <= shortCast.DistanceM+3.5 {
		t.Fatalf("expected mid cast in %s farther than short cast, got %+v", fishai.ZoneMidDistance, midCast)
	}

	// 3. Long Cast (90% power) -> Far-Deep Zone
	longCast, err := ValidateAndComputeCastWithEnv(CastInput{
		StationID: 12, StationTf: stTf, Power: 0.90, DirX: 0.0, DirZ: 1.0, ReleaseAngleDeg: 42.0, Gear: starterGear,
	})
	if err != nil {
		t.Fatalf("long cast err: %v", err)
	}
	if longCast.Zone != fishai.ZoneFarDeep || longCast.DistanceM <= midCast.DistanceM+4.5 {
		t.Fatalf("expected long cast in %s farther than mid cast, got %+v", fishai.ZoneFarDeep, longCast)
	}

	// 4. Upgraded Pro Gear + Skill Level casts farther than Starter Gear at identical 85% power
	proGear := GearStats{
		RodID:           "rod_titan_babon",
		CastDistanceM:   25.0,
		DragSmoothness:  0.96,
		LineAeroFactor:  1.04,
		BaitWeightRatio: 1.04,
		DurabilityRatio: 1.00,
		PlayerLevel:     15,
	}
	starter85, _ := ValidateAndComputeCastWithEnv(CastInput{
		StationID: 12, StationTf: stTf, Power: 0.85, DirZ: 1.0, ReleaseAngleDeg: 42.0, Gear: starterGear,
	})
	pro85, _ := ValidateAndComputeCastWithEnv(CastInput{
		StationID: 12, StationTf: stTf, Power: 0.85, DirZ: 1.0, ReleaseAngleDeg: 42.0, Gear: proGear,
	})
	if pro85.DistanceM <= starter85.DistanceM+1.5 {
		t.Fatalf("expected pro gear (%.2fm) to outcast starter gear (%.2fm)", pro85.DistanceM, starter85.DistanceM)
	}

	// 5. Wind Vector affects distance & crosswind drift
	tailwind, _ := ValidateAndComputeCastWithEnv(CastInput{
		StationID: 12, StationTf: stTf, Power: 0.70, DirZ: 1.0, Gear: starterGear, WindDirX: 1.0, WindDirZ: 1.0, WindSpeedMPS: 3.5,
	})
	headwind, _ := ValidateAndComputeCastWithEnv(CastInput{
		StationID: 12, StationTf: stTf, Power: 0.70, DirZ: 1.0, Gear: starterGear, WindDirX: -1.0, WindDirZ: -1.0, WindSpeedMPS: 3.5,
	})
	if tailwind.DistanceM <= headwind.DistanceM || tailwind.BobberX <= headwind.BobberX {
		t.Fatalf("expected wind to shift distance and lateral drift: tail=%+v head=%+v", tailwind, headwind)
	}

	// 6. Reject out-of-lane / backward invalid cast direction
	_, errBad := ValidateAndComputeCastWithEnv(CastInput{
		StationID: 12, StationTf: stTf, Power: 0.80, DirX: 0.92, DirZ: 1.0, Gear: starterGear,
	})
	if !errors.Is(errBad, ErrInvalidCastDirection) {
		t.Fatalf("expected ErrInvalidCastDirection, got %v", errBad)
	}
}

func TestZoneFishAIEcologicalVariation(t *testing.T) {
	rng := rand.New(rand.NewSource(42))
	nearBabon, farBabon := 0, 0
	nearLele, farLele := 0, 0

	for i := 0; i < 600; i++ {
		rNear := fishai.RollEncounterForZone(rng, fishai.EncounterRollContext{
			PondID: "pond_subang", Weather: "clear", WindSpeedMPS: 1.2, Zone: fishai.ZoneNearShore,
		})
		if rNear.Profile.SpeciesID == "ikan_mas_babon" {
			nearBabon++
		}
		if rNear.Profile.SpeciesID == "lele_master" {
			nearLele++
		}

		rFar := fishai.RollEncounterForZone(rng, fishai.EncounterRollContext{
			PondID: "pond_subang", Weather: "clear", WindSpeedMPS: 1.2, Zone: fishai.ZoneFarDeep,
		})
		if rFar.Profile.SpeciesID == "ikan_mas_babon" {
			farBabon++
		}
		if rFar.Profile.SpeciesID == "lele_master" {
			farLele++
		}
	}

	if nearLele <= farLele {
		t.Fatalf("expected Lele more active near shore (%d) than far deep (%d)", nearLele, farLele)
	}
	if farBabon <= nearBabon {
		t.Fatalf("expected calm-weather Babon more active in far deep (%d) than near shore (%d)", farBabon, nearBabon)
	}
}
