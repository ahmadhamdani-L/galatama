package fishai

import (
	"math/rand"
	"testing"
)

func TestHotspotsAndProximity(t *testing.T) {
	rng := rand.New(rand.NewSource(42))
	hs := NewDefaultPondHotspots(rng)
	if len(hs) == 0 {
		t.Fatalf("expected non-empty default hotspots")
	}
	StepPondHotspots(hs, "light_rain", 2.0, rng)
	prox, spooked := EvaluateHotspotProximity(hs, hs[0].X, hs[0].Z, 0.55, "medium")
	if prox <= 0.5 {
		t.Fatalf("expected high proximity on hotspot center, got %.2f", prox)
	}
	if spooked {
		t.Fatalf("medium cast should not spook fish")
	}
	_, heavySpook := EvaluateHotspotProximity(hs, hs[0].X, hs[0].Z, 0.99, "large")
	_ = heavySpook // valid boolean check without panicking
}

func TestBaitSuitabilityAffectsBiteDelayRealistically(t *testing.T) {
	rngFast := rand.New(rand.NewSource(101))
	rngSlow := rand.New(rand.NewSource(101))

	var sumFast, sumSlow float64
	const samples = 40
	for i := 0; i < samples; i++ {
		fGood := RollEncounterForZone(rngFast, EncounterRollContext{
			PondID:          "pond_jakarta_lele",
			Zone:            "mid_zone",
			Weather:         "clear",
			TimeOfDay:       "day",
			BaitQualityTier: "specialized",
			BaitAffinity:    map[string]float64{"lele_master": 1.48, "bawal": 1.22},
			DelayScale:      1.0,
		})
		fBad := RollEncounterForZone(rngSlow, EncounterRollContext{
			PondID:          "pond_jakarta_lele",
			Zone:            "mid_zone",
			Weather:         "clear",
			TimeOfDay:       "day",
			BaitQualityTier: "poor",
			BaitAffinity:    map[string]float64{"lele_master": 0.48, "ikan_mas": 0.50},
			DelayScale:      1.0,
		})
		if fGood.WeightKg <= 0 || fBad.WeightKg <= 0 {
			t.Fatalf("expected positive fish weight")
		}
		if fGood.BiteWindowSec < 1.3 || fGood.BiteWindowSec > 2.5 {
			t.Fatalf("unexpected skill bite window: %.2fs", fGood.BiteWindowSec)
		}
		sumFast += fGood.BiteDelaySec
		sumSlow += fBad.BiteDelaySec
	}
	avgFast := sumFast / samples
	avgSlow := sumSlow / samples
	if avgFast >= 16.0 {
		t.Fatalf("matched specialist bait took too long on average: %.2fs", avgFast)
	}
	if avgSlow < 28.0 {
		t.Fatalf("mismatched poor bait should wait >=28s on average so 30s alert triggers, got %.2fs", avgSlow)
	}
	if avgSlow <= avgFast*2.0 {
		t.Fatalf("expected poor bait delay (%.2fs) to be >2x matched bait delay (%.2fs)", avgSlow, avgFast)
	}
}

func TestPreBiteStateProgression(t *testing.T) {
	if s := PreBiteStateForProgress(0.10); s == "" {
		t.Fatalf("expected valid early state")
	}
	if s := PreBiteStateForProgress(0.95); s == "" {
		t.Fatalf("expected valid late state")
	}
	rng := rand.New(rand.NewSource(7))
	rolled := RollEncounter(rng, "pond_subang", "overcast", map[string]float64{"ikan_mas_babon": 1.35}, 0.5)
	if rolled.Profile.SpeciesID == "" || rolled.WeightKg <= 0 {
		t.Fatalf("expected valid RollEncounter result: %+v", rolled)
	}
}
