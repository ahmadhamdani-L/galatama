package inventory_test

import (
	"context"
	"slices"
	"testing"

	"galatama/backend/internal/database"
	"galatama/backend/internal/inventory"
)

func TestBaitCraftingCrossUserIsolationAndServerRestartPersistence(t *testing.T) {
	ctx := context.Background()
	store := database.NewMemoryStore()

	uA, _, _, err := store.CreateGuestUser(ctx, "user_a", "dev_a", "sec_a", "AnglerA", "ref_a")
	if err != nil {
		t.Fatalf("create user A: %v", err)
	}
	uB, _, _, err := store.CreateGuestUser(ctx, "user_b", "dev_b", "sec_b", "AnglerB", "ref_b")
	if err != nil {
		t.Fatalf("create user B: %v", err)
	}
	// Grant Kroto to user B so user B crafts a same-named recipe containing banned Kroto
	if _, err := store.AdjustInventoryItem(ctx, uB.ID, "bait_ingredient", "ing_kroto_kristal", 3, nil); err != nil {
		t.Fatalf("grant kroto: %v", err)
	}

	svc1 := inventory.NewService(store)

	// Both players craft recipes with the EXACT same display name ("Racikan Gurih Manis")
	stA, _, profA, err := svc1.CraftOplosanWithParams(ctx, uA.ID, inventory.CraftParams{
		RecipeName:    "Racikan Gurih Manis",
		Ingredients:   map[string]int{"ing_pelet_halus": 2, "ing_tepung_pengikat": 1, "ing_essen_lele": 1},
		LiquidRatio:   0.50,
		KneadLevel:    0.55,
		BaitSize:      "medium",
		TargetSpecies: "lele_master",
		SaveRecipe:    false,
	})
	if err != nil {
		t.Fatalf("craft A: %v", err)
	}

	stB, _, profB, err := svc1.CraftOplosanWithParams(ctx, uB.ID, inventory.CraftParams{
		RecipeName:    "Racikan Gurih Manis",
		Ingredients:   map[string]int{"ing_pelet_halus": 1, "ing_kroto_kristal": 1, "ing_vanili_wangi": 1},
		LiquidRatio:   0.48,
		KneadLevel:    0.52,
		BaitSize:      "medium",
		TargetSpecies: "lele_master",
		SaveRecipe:    false,
	})
	if err != nil {
		t.Fatalf("craft B: %v", err)
	}

	if stA.ItemID == stB.ItemID {
		t.Fatalf("expected distinct content-addressed bait_item_id for different recipes sharing same name, got %s", stA.ItemID)
	}
	if slices.Contains(profA.IngredientIDs, "ing_kroto_kristal") {
		t.Fatalf("user A legal recipe polluted with kroto: %v", profA.IngredientIDs)
	}
	if !slices.Contains(profB.IngredientIDs, "ing_kroto_kristal") {
		t.Fatalf("user B kroto recipe missing kroto: %v", profB.IngredientIDs)
	}

	// Simulate COLD SERVER RESTART (fresh inventory.Service with empty in-memory craftedProfiles map!)
	svcAfterRestart := inventory.NewService(store)

	rehydratedA := svcAfterRestart.LookupBaitProfileForPlayer(uA.ID, stA.ItemID)
	rehydratedB := svcAfterRestart.LookupBaitProfileForPlayer(uB.ID, stB.ItemID)

	if slices.Contains(rehydratedA.IngredientIDs, "ing_kroto_kristal") || rehydratedA.TextureClass != profA.TextureClass {
		t.Fatalf("rehydrated A mismatch after restart: got %+v want %+v", rehydratedA, profA)
	}
	if !slices.Contains(rehydratedB.IngredientIDs, "ing_kroto_kristal") || rehydratedB.WaterStabilitySec != profB.WaterStabilitySec {
		t.Fatalf("rehydrated B lost prohibited kroto or water stability after restart: got %+v want %+v", rehydratedB, profB)
	}
}
