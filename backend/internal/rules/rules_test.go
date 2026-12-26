package rules

import (
	"testing"

	"galatama/backend/internal/database"
)

func TestPondRulePresetsDistinctAndConfigurable(t *testing.T) {
	jakarta := ForPond("pond_jakarta_lele")
	cikole := ForPond("pond_cikole")

	if !jakarta.RequireBarbless || jakarta.MaxHooksPerRig != 1 {
		t.Fatalf("expected Jakarta Galatama Lele to enforce single barbless hook, got %+v", jakarta)
	}
	if cikole.MaxHooksPerRig != 2 || cikole.RequireBarbless {
		t.Fatalf("expected Cikole preset to allow 2-hook rigs without strict barbless rule, got %+v", cikole)
	}

	// Test banned Kroto in Jakarta Lele vs allowed in Cikole
	rod := database.EquipmentItem{ID: "rod_bamboo_starter", MaxTensionKg: 6.5}
	line := database.EquipmentItem{ID: "line_mono_6lb", MaxTensionKg: 5.8}
	validHook := database.EquipmentItem{
		ID: "hook_carbon_s6",
		Stats: map[string]string{"hook_type": "single_barbless", "hook_size": "6", "barbless": "true", "max_hooks": "1"},
	}

	vJakarta := jakarta.ValidateEquipmentAndBait(1, rod, line, validHook, []string{"ing_pelet_halus", "ing_kroto_kristal"}, 0)
	if !vJakarta.Violated || vJakarta.Violation != ViolationIllegalBait {
		t.Fatalf("expected Kroto to trigger illegal_bait in Jakarta Galatama Lele, got %+v", vJakarta)
	}

	vCikole := cikole.ValidateEquipmentAndBait(1, rod, line, validHook, []string{"ing_pelet_halus", "ing_kroto_kristal"}, 0)
	if vCikole.Violated {
		t.Fatalf("expected Kroto to be allowed in Cikole, got %+v", vCikole)
	}

	// Test illegal barbed treble garong hook rejection + DQ escalation
	garongHook := database.EquipmentItem{
		ID:   "hook_garong_barbed",
		Name: "Kail Garong Treble Beruit #1",
		Stats: map[string]string{"hook_type": "treble_barbed", "hook_size": "1", "barbless": "false", "max_hooks": "3"},
	}
	vHook := jakarta.ValidateEquipmentAndBait(1, rod, line, garongHook, []string{"ing_pelet_halus"}, 3)
	if !vHook.Violated || vHook.Violation != ViolationIllegalHook || !vHook.Disqualified || vHook.Penalty != PenaltyDisqualification {
		t.Fatalf("expected 4th strike with illegal garong hook to trigger disqualification, got %+v", vHook)
	}
}

func TestMandatoryMouthHookValidation(t *testing.T) {
	pr := ForPond("pond_jakarta_lele")

	if v := pr.ValidateLandedCatch(HookMouth, false, 0); v.Violated {
		t.Fatalf("mouth-hooked fish must be valid, got %+v", v)
	}

	for _, foul := range []HookLocation{HookBody, HookTail, HookFin, HookGill, HookHead} {
		v := pr.ValidateLandedCatch(foul, false, 0)
		if !v.Violated || v.Violation != ViolationFoulHook || v.Penalty != PenaltyInvalidCatch {
			t.Fatalf("foul-hook location %s must be rejected as invalid_catch, got %+v", foul, v)
		}
	}
}
