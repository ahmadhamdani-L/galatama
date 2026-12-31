package database

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
)

func (s *PostgresStore) ListEquipmentCatalog(ctx context.Context) ([]EquipmentItem, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT id, category, name, rarity, min_level, COALESCE(gold_price,0), COALESCE(diamond_price,0),
		       max_tension_kg::float8, cast_distance_m::float8, drag_smoothness::float8, durability_max, stats_json
		FROM equipment WHERE is_active = TRUE ORDER BY id
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]EquipmentItem, 0)
	for rows.Next() {
		var it EquipmentItem
		var rawStats []byte
		if err := rows.Scan(&it.ID, &it.Category, &it.Name, &it.Rarity, &it.MinLevel, &it.GoldPrice, &it.DiamondPrice,
			&it.MaxTensionKg, &it.CastDistanceM, &it.DragSmoothness, &it.DurabilityMax, &rawStats); err != nil {
			return nil, err
		}
		_ = json.Unmarshal(rawStats, &it.Stats)
		out = append(out, it)
	}
	if len(out) == 0 {
		return DefaultEquipmentCatalog(), nil
	}
	return out, rows.Err()
}

func (s *PostgresStore) ListOwnedEquipment(ctx context.Context, userID string) ([]OwnedEquipment, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT equipment_id, user_id::text, durability_current, upgrade_level, acquired_source, acquired_at
		FROM equipment_ownership WHERE user_id = $1 ORDER BY equipment_id
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]OwnedEquipment, 0)
	for rows.Next() {
		var it OwnedEquipment
		if err := rows.Scan(&it.EquipmentID, &it.UserID, &it.DurabilityCurrent, &it.UpgradeLevel, &it.AcquiredSource, &it.AcquiredAt); err != nil {
			return nil, err
		}
		out = append(out, it)
	}
	return out, rows.Err()
}

func (s *PostgresStore) GrantEquipmentOwnership(ctx context.Context, userID, equipmentID, source string) error {
	_, err := s.pool.Exec(ctx, `
		INSERT INTO equipment_ownership (user_id, equipment_id, durability_current, acquired_source)
		SELECT $1, id, durability_max, $3 FROM equipment WHERE id = $2
	`, userID, equipmentID, source)
	return mapPgError(err)
}

func (s *PostgresStore) AdjustEquipmentDurability(ctx context.Context, userID, equipmentID string, delta int) (*OwnedEquipment, error) {
	var out OwnedEquipment
	err := s.purchaseDB(ctx).QueryRow(ctx, `
		UPDATE equipment_ownership eo
		SET durability_current = GREATEST(0, LEAST(e.durability_max, eo.durability_current + $3))
		FROM equipment e
		WHERE eo.user_id = $1 AND eo.equipment_id = $2 AND e.id = eo.equipment_id
		RETURNING eo.equipment_id, eo.user_id::text, eo.durability_current, eo.upgrade_level, eo.acquired_source, eo.acquired_at
	`, userID, equipmentID, delta).Scan(&out.EquipmentID, &out.UserID, &out.DurabilityCurrent, &out.UpgradeLevel, &out.AcquiredSource, &out.AcquiredAt)
	if err != nil {
		return nil, mapPgError(err)
	}
	return &out, nil
}

func (s *PostgresStore) EquipGearItem(ctx context.Context, userID, equipmentID string) (*PlayerProfile, error) {
	var cat string
	var rawStats []byte
	err := s.pool.QueryRow(ctx, `
		SELECT e.category, e.stats_json
		FROM equipment_ownership eo
		JOIN equipment e ON e.id = eo.equipment_id
		WHERE eo.user_id = $1 AND eo.equipment_id = $2
	`, userID, equipmentID).Scan(&cat, &rawStats)
	if err != nil {
		return nil, mapPgError(err)
	}

	var stats map[string]string
	_ = json.Unmarshal(rawStats, &stats)

	var query string
	val := equipmentID
	switch cat {
	case "rod":
		query = `UPDATE player_profiles SET equipped_rod_id = $2, updated_at = NOW() WHERE user_id = $1`
	case "reel":
		query = `UPDATE player_profiles SET equipped_reel_id = $2, updated_at = NOW() WHERE user_id = $1`
	case "line":
		query = `UPDATE player_profiles SET equipped_line_id = $2, updated_at = NOW() WHERE user_id = $1`
	case "hook":
		query = `UPDATE player_profiles SET equipped_hook_id = $2, updated_at = NOW() WHERE user_id = $1`
	case "cosmetic":
		if stats["slot"] == "hat" {
			val = stats["hat_id"]
			if val == "" {
				val = strings.TrimPrefix(equipmentID, "hat_")
			}
			query = `UPDATE player_profiles SET hat_cosmetic = $2, updated_at = NOW() WHERE user_id = $1`
		} else if stats["slot"] == "starlight" {
			val = stats["starlight_id"]
			if val == "" {
				val = strings.TrimPrefix(equipmentID, "cosmetic_")
			}
			query = `UPDATE player_profiles SET starlight_cosmetic = $2, updated_at = NOW() WHERE user_id = $1`
		} else {
			val = stats["skin_id"]
			if val == "" {
				val = strings.TrimPrefix(equipmentID, "skin_")
			}
			query = `UPDATE player_profiles SET character_skin = $2, updated_at = NOW() WHERE user_id = $1`
		}
	default:
		return nil, errors.New("unsupported equipment category")
	}

	if _, err := s.pool.Exec(ctx, query, userID, val); err != nil {
		return nil, mapPgError(err)
	}
	p, _, err := s.GetProfileAndCurrencies(ctx, userID)
	return p, err
}

func (s *PostgresStore) ListBaitIngredients(ctx context.Context) ([]BaitIngredient, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT id, name, ingredient_type, gold_price, species_affinity
		FROM bait_ingredients ORDER BY id
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]BaitIngredient, 0)
	for rows.Next() {
		var b BaitIngredient
		var rawAff []byte
		if err := rows.Scan(&b.ID, &b.Name, &b.IngredientType, &b.GoldPrice, &rawAff); err != nil {
			return nil, err
		}
		_ = json.Unmarshal(rawAff, &b.SpeciesAffinity)
		out = append(out, b)
	}
	if len(out) == 0 {
		return DefaultBaitIngredients(), nil
	}
	return out, rows.Err()
}

func (s *PostgresStore) ListPlayerInventory(ctx context.Context, userID string) ([]InventoryStack, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT user_id::text, item_type, item_id, quantity, metadata, updated_at
		FROM player_inventory WHERE user_id = $1 AND quantity > 0 ORDER BY item_id
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]InventoryStack, 0)
	for rows.Next() {
		var st InventoryStack
		var rawMeta []byte
		if err := rows.Scan(&st.UserID, &st.ItemType, &st.ItemID, &st.Quantity, &rawMeta, &st.UpdatedAt); err != nil {
			return nil, err
		}
		_ = json.Unmarshal(rawMeta, &st.Affinity)
		out = append(out, st)
	}
	return out, rows.Err()
}

func (s *PostgresStore) AdjustInventoryItem(ctx context.Context, userID, itemType, itemID string, delta int, affinity map[string]float64) (*InventoryStack, error) {
	tx, err := s.purchaseDB(ctx).Begin(ctx)
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	metaRaw := []byte("{}")
	if len(affinity) > 0 {
		metaRaw, _ = json.Marshal(affinity)
	}

	var curQty int
	err = tx.QueryRow(ctx, `
		SELECT quantity FROM player_inventory
		WHERE user_id = $1 AND item_type = $2 AND item_id = $3
		FOR UPDATE
	`, userID, itemType, itemID).Scan(&curQty)
	if errors.Is(err, pgx.ErrNoRows) {
		if delta < 0 {
			return nil, ErrInsufficientFunds
		}
		var st InventoryStack
		err = tx.QueryRow(ctx, `
			INSERT INTO player_inventory (user_id, item_type, item_id, quantity, metadata)
			VALUES ($1, $2, $3, $4, $5::jsonb)
			RETURNING user_id::text, item_type, item_id, quantity, updated_at
		`, userID, itemType, itemID, delta, string(metaRaw)).Scan(&st.UserID, &st.ItemType, &st.ItemID, &st.Quantity, &st.UpdatedAt)
		if err != nil {
			return nil, mapPgError(err)
		}
		st.Affinity = affinity
		if err := tx.Commit(ctx); err != nil {
			return nil, err
		}
		return &st, nil
	} else if err != nil {
		return nil, mapPgError(err)
	}

	if curQty+delta < 0 {
		return nil, ErrInsufficientFunds
	}
	var st InventoryStack
	var outMeta []byte
	err = tx.QueryRow(ctx, `
		UPDATE player_inventory
		SET quantity = quantity + $4,
		    metadata = CASE WHEN $5::text <> '{}' THEN $5::jsonb ELSE metadata END,
		    updated_at = NOW()
		WHERE user_id = $1 AND item_type = $2 AND item_id = $3
		RETURNING user_id::text, item_type, item_id, quantity, metadata, updated_at
	`, userID, itemType, itemID, delta, string(metaRaw)).Scan(&st.UserID, &st.ItemType, &st.ItemID, &st.Quantity, &outMeta, &st.UpdatedAt)
	if err != nil {
		return nil, mapPgError(err)
	}
	_ = json.Unmarshal(outMeta, &st.Affinity)
	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	return &st, nil
}

func (s *PostgresStore) SaveBaitRecipe(ctx context.Context, rec BaitRecipe) (*BaitRecipe, error) {
	rawIng, _ := json.Marshal(rec.IngredientRatios)
	if rec.LiquidRatio <= 0 {
		rec.LiquidRatio = 0.50
	}
	if rec.KneadLevel <= 0 {
		rec.KneadLevel = 0.55
	}
	if rec.BaitSize == "" {
		rec.BaitSize = "medium"
	}
	if strings.TrimSpace(rec.BaitItemID) == "" {
		rec.BaitItemID = "bait_recipe_" + strings.ToLower(strings.ReplaceAll(strings.TrimSpace(rec.RecipeName), " ", "_"))
	}
	var out BaitRecipe
	var storedIng []byte
	err := s.pool.QueryRow(ctx, `
		INSERT INTO bait_recipes (
			user_id, bait_item_id, recipe_name, ingredients_json, target_species,
			liquid_ratio, knead_level, firmness, bait_size, texture_class, aroma_label, quality_tier, times_crafted
		)
		VALUES ($1, $2, $3, $4::jsonb, $5, $6, $7, $8, $9, $10, $11, $12, $13)
		ON CONFLICT (user_id, bait_item_id) DO UPDATE SET
			recipe_name = EXCLUDED.recipe_name,
			ingredients_json = EXCLUDED.ingredients_json,
			target_species = EXCLUDED.target_species,
			liquid_ratio = EXCLUDED.liquid_ratio,
			knead_level = EXCLUDED.knead_level,
			firmness = EXCLUDED.firmness,
			bait_size = EXCLUDED.bait_size,
			texture_class = EXCLUDED.texture_class,
			aroma_label = EXCLUDED.aroma_label,
			quality_tier = EXCLUDED.quality_tier,
			times_crafted = bait_recipes.times_crafted + EXCLUDED.times_crafted,
			updated_at = NOW()
		RETURNING id::text, user_id::text, COALESCE(bait_item_id,''), recipe_name, ingredients_json, COALESCE(target_species,''),
		          liquid_ratio::float8, knead_level::float8, firmness::float8, COALESCE(bait_size,'medium'),
		          COALESCE(texture_class,'soft_dough'), COALESCE(aroma_label,''), COALESCE(quality_tier,'average'),
		          times_crafted, created_at
	`, rec.UserID, rec.BaitItemID, rec.RecipeName, string(rawIng), rec.TargetSpecies,
		rec.LiquidRatio, rec.KneadLevel, rec.Firmness, rec.BaitSize, rec.TextureClass, rec.AromaLabel, rec.QualityTier, rec.TimesCrafted).Scan(
		&out.ID, &out.UserID, &out.BaitItemID, &out.RecipeName, &storedIng, &out.TargetSpecies,
		&out.LiquidRatio, &out.KneadLevel, &out.Firmness, &out.BaitSize,
		&out.TextureClass, &out.AromaLabel, &out.QualityTier,
		&out.TimesCrafted, &out.CreatedAt,
	)
	if err != nil {
		return nil, mapPgError(err)
	}
	_ = json.Unmarshal(storedIng, &out.IngredientRatios)
	return &out, nil
}

func (s *PostgresStore) ListBaitRecipes(ctx context.Context, userID string) ([]BaitRecipe, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT id::text, user_id::text, COALESCE(bait_item_id,''), recipe_name, ingredients_json, COALESCE(target_species,''),
		       liquid_ratio::float8, knead_level::float8, firmness::float8, COALESCE(bait_size,'medium'),
		       COALESCE(texture_class,'soft_dough'), COALESCE(aroma_label,''), COALESCE(quality_tier,'average'),
		       times_crafted, created_at
		FROM bait_recipes WHERE user_id = $1 ORDER BY recipe_name
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]BaitRecipe, 0)
	for rows.Next() {
		var r BaitRecipe
		var raw []byte
		if err := rows.Scan(
			&r.ID, &r.UserID, &r.BaitItemID, &r.RecipeName, &raw, &r.TargetSpecies,
			&r.LiquidRatio, &r.KneadLevel, &r.Firmness, &r.BaitSize,
			&r.TextureClass, &r.AromaLabel, &r.QualityTier,
			&r.TimesCrafted, &r.CreatedAt,
		); err != nil {
			return nil, err
		}
		_ = json.Unmarshal(raw, &r.IngredientRatios)
		out = append(out, r)
	}
	return out, rows.Err()
}

func (s *PostgresStore) EquipBait(ctx context.Context, userID, baitItemID string) (*PlayerProfile, error) {
	if baitItemID != "bait_pelet_standar" {
		var qty int
		err := s.pool.QueryRow(ctx, `
			SELECT quantity FROM player_inventory
			WHERE user_id = $1 AND item_type = 'prepared_bait' AND item_id = $2
		`, userID, baitItemID).Scan(&qty)
		if err != nil || qty <= 0 {
			return nil, errors.New("prepared bait not in inventory")
		}
	}
	_, err := s.pool.Exec(ctx, `
		UPDATE player_profiles SET equipped_bait_id = $2, updated_at = NOW() WHERE user_id = $1
	`, userID, baitItemID)
	if err != nil {
		return nil, mapPgError(err)
	}
	p, _, err := s.GetProfileAndCurrencies(ctx, userID)
	return p, err
}

func (s *PostgresStore) SetVIPStatus(ctx context.Context, userID string, tier int, expiresAt time.Time) (*PlayerProfile, error) {
	_, err := s.purchaseDB(ctx).Exec(ctx, `
		UPDATE player_profiles SET vip_tier = $2, vip_expires_at = $3, updated_at = NOW() WHERE user_id = $1
	`, userID, tier, expiresAt.UTC())
	if err != nil {
		return nil, mapPgError(err)
	}
	p, _, err := s.GetProfileAndCurrencies(ctx, userID)
	return p, err
}

func (s *PostgresStore) RecordFishingAttempt(ctx context.Context, attempt FishingAttempt) error {
	var stationParam any
	if attempt.StationNumber >= 1 && attempt.StationNumber <= 50 {
		stationParam = attempt.StationNumber
	}
	_, err := s.pool.Exec(ctx, `
		INSERT INTO fishing_history (encounter_id, user_id, room_id, pond_id, station_number, rod_id, bait_item_id, outcome, species_id, weight_kg, fight_duration_ms)
		VALUES ($1, $2, NULLIF($3,''), $4, $5, $6, NULLIF($7,''), $8, NULLIF($9,''), NULLIF($10, 0), $11)
		ON CONFLICT (encounter_id) DO NOTHING
	`, attempt.EncounterID, attempt.UserID, attempt.RoomID, attempt.PondID, stationParam, attempt.RodID, attempt.BaitItemID, attempt.Outcome, attempt.SpeciesID, attempt.WeightKg, attempt.FightDurationMs)
	return mapPgError(err)
}

func (s *PostgresStore) RecordLandedCatch(ctx context.Context, attempt FishingAttempt, catch CatchRecord, rewardIdempKey string) (*CatchRecord, *PlayerProfile, *Currencies, []AchievementRecord, error) {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, nil, nil, nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var existing CatchRecord
	err = tx.QueryRow(ctx, `
		SELECT id::text, encounter_id, user_id::text, COALESCE(room_id,''), COALESCE(tournament_id::text,''), pond_id, species_id,
		       COALESCE(species_name,''), rarity, weight_kg::float8, length_cm::float8, COALESCE(hook_location,'mouth'), is_valid_catch,
		       is_trophy, gold_awarded, xp_awarded, caught_at
		FROM catch_records WHERE encounter_id = $1
	`, catch.EncounterID).Scan(
		&existing.ID, &existing.EncounterID, &existing.UserID, &existing.RoomID, &existing.TournamentID, &existing.PondID,
		&existing.SpeciesID, &existing.SpeciesName, &existing.Rarity, &existing.WeightKg, &existing.LengthCm,
		&existing.HookLocation, &existing.IsValidCatch, &existing.IsTrophy, &existing.GoldAwarded, &existing.XPAwarded, &existing.CaughtAt,
	)
	if err == nil {
		_ = tx.Commit(ctx)
		p, c, errP := s.GetProfileAndCurrencies(ctx, catch.UserID)
		achs, _ := s.ListAchievements(ctx, catch.UserID)
		return &existing, p, c, achs, errP
	}

	var stationParam any
	if attempt.StationNumber >= 1 && attempt.StationNumber <= 50 {
		stationParam = attempt.StationNumber
	}
	_, err = tx.Exec(ctx, `
		INSERT INTO fishing_history (encounter_id, user_id, room_id, pond_id, station_number, rod_id, bait_item_id, outcome, species_id, weight_kg, fight_duration_ms)
		VALUES ($1, $2, NULLIF($3,''), $4, $5, $6, NULLIF($7,''), 'landed', $8, $9, $10)
		ON CONFLICT (encounter_id) DO UPDATE SET outcome = 'landed', weight_kg = EXCLUDED.weight_kg
	`, attempt.EncounterID, catch.UserID, catch.RoomID, catch.PondID, stationParam, attempt.RodID, attempt.BaitItemID, catch.SpeciesID, catch.WeightKg, attempt.FightDurationMs)
	if err != nil {
		return nil, nil, nil, nil, mapPgError(err)
	}

	var tournParam any
	if catch.TournamentID != "" {
		tournParam = catch.TournamentID
	}
	hookLoc := catch.HookLocation
	if hookLoc == "" {
		hookLoc = "mouth"
	}
	speciesName := catch.SpeciesName
	if speciesName == "" {
		speciesName = catch.SpeciesID
	}
	err = tx.QueryRow(ctx, `
		INSERT INTO catch_records (encounter_id, user_id, room_id, tournament_id, pond_id, species_id, species_name, rarity, weight_kg, length_cm, hook_location, is_valid_catch, is_trophy, gold_awarded, xp_awarded)
		VALUES ($1, $2, NULLIF($3,''), $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)
		RETURNING id::text, caught_at
	`, catch.EncounterID, catch.UserID, catch.RoomID, tournParam, catch.PondID, catch.SpeciesID, speciesName, catch.Rarity, catch.WeightKg, catch.LengthCm, hookLoc, catch.IsValidCatch, catch.IsTrophy, catch.GoldAwarded, catch.XPAwarded).Scan(&catch.ID, &catch.CaughtAt)
	if err != nil {
		return nil, nil, nil, nil, mapPgError(err)
	}
	catch.HookLocation = hookLoc
	catch.SpeciesName = speciesName

	var newXP int64
	var totalCatches int
	err = tx.QueryRow(ctx, `
		UPDATE player_profiles
		SET total_catches = total_catches + 1,
		    heaviest_catch_kg = GREATEST(heaviest_catch_kg, $2),
		    xp = xp + $3,
		    level = LEAST(99, 1 + ((xp + $3) / 350)::int),
		    updated_at = NOW()
		WHERE user_id = $1
		RETURNING xp, total_catches
	`, catch.UserID, catch.WeightKg, catch.XPAwarded).Scan(&newXP, &totalCatches)
	if err != nil {
		return nil, nil, nil, nil, mapPgError(err)
	}
	_ = newXP

	if catch.GoldAwarded > 0 && rewardIdempKey != "" {
		var balAfter int64
		err = tx.QueryRow(ctx, `
			UPDATE currencies SET gold_balance = gold_balance + $2, version = version + 1, updated_at = NOW()
			WHERE user_id = $1 RETURNING gold_balance
		`, catch.UserID, catch.GoldAwarded).Scan(&balAfter)
		if err != nil {
			return nil, nil, nil, nil, mapPgError(err)
		}
		_, err = tx.Exec(ctx, `
			INSERT INTO currency_transactions (user_id, idempotency_key, currency_type, delta, balance_after, reason, reference_type, reference_id)
			VALUES ($1, $2, 'gold', $3, $4, 'landed_catch', 'encounter', $5)
			ON CONFLICT (idempotency_key) DO NOTHING
		`, catch.UserID, rewardIdempKey, catch.GoldAwarded, balAfter, catch.EncounterID)
		if err != nil {
			return nil, nil, nil, nil, mapPgError(err)
		}
	}

	// Upsert achievements
	if err := upsertPgAchievement(ctx, tx, catch.UserID, "first_catch", int64(totalCatches), 1); err != nil {
		return nil, nil, nil, nil, err
	}
	if err := upsertPgAchievement(ctx, tx, catch.UserID, "master_10_catches", int64(totalCatches), 10); err != nil {
		return nil, nil, nil, nil, err
	}
	if catch.WeightKg >= 5.0 {
		if err := upsertPgAchievement(ctx, tx, catch.UserID, "babon_hunter_5kg", 1, 1); err != nil {
			return nil, nil, nil, nil, err
		}
	}

	if err := tx.Commit(ctx); err != nil {
		return nil, nil, nil, nil, err
	}
	p, c, err := s.GetProfileAndCurrencies(ctx, catch.UserID)
	achs, _ := s.ListAchievements(ctx, catch.UserID)
	return &catch, p, c, achs, err
}

func upsertPgAchievement(ctx context.Context, tx pgx.Tx, userID, code string, progress, target int64) error {
	_, err := tx.Exec(ctx, `
		INSERT INTO achievements (user_id, achievement_code, progress_value, target_value, unlocked_at)
		VALUES ($1, $2, $3::int, $4::int, CASE WHEN $3::int >= $4::int THEN NOW() ELSE NULL END)
		ON CONFLICT (user_id, achievement_code) DO UPDATE SET
			progress_value = GREATEST(achievements.progress_value, EXCLUDED.progress_value),
			unlocked_at = COALESCE(achievements.unlocked_at, CASE WHEN GREATEST(achievements.progress_value, EXCLUDED.progress_value) >= achievements.target_value THEN NOW() ELSE NULL END)
	`, userID, code, progress, target)
	return mapPgError(err)
}

func (s *PostgresStore) ListRecentCatches(ctx context.Context, userID string, limit int) ([]CatchRecord, error) {
	if limit <= 0 {
		limit = 20
	}
	rows, err := s.purchaseDB(ctx).Query(ctx, `
		SELECT id::text, encounter_id, user_id::text, COALESCE(room_id,''), COALESCE(tournament_id::text,''), pond_id, species_id,
		       COALESCE(NULLIF(species_name,''), species_id), rarity, weight_kg::float8, length_cm::float8,
		       COALESCE(NULLIF(hook_location,''), 'mouth'), is_valid_catch, is_trophy, gold_awarded, xp_awarded, caught_at
		FROM catch_records WHERE user_id = $1 ORDER BY caught_at DESC LIMIT $2
	`, userID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]CatchRecord, 0)
	for rows.Next() {
		var c CatchRecord
		if err := rows.Scan(&c.ID, &c.EncounterID, &c.UserID, &c.RoomID, &c.TournamentID, &c.PondID, &c.SpeciesID, &c.SpeciesName, &c.Rarity, &c.WeightKg, &c.LengthCm, &c.HookLocation, &c.IsValidCatch, &c.IsTrophy, &c.GoldAwarded, &c.XPAwarded, &c.CaughtAt); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}

func (s *PostgresStore) ListAchievements(ctx context.Context, userID string) ([]AchievementRecord, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT achievement_code, progress_value, target_value, unlocked_at
		FROM achievements WHERE user_id = $1 ORDER BY achievement_code
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]AchievementRecord, 0)
	for rows.Next() {
		var a AchievementRecord
		if err := rows.Scan(&a.AchievementCode, &a.ProgressValue, &a.TargetValue, &a.UnlockedAt); err != nil {
			return nil, err
		}
		out = append(out, a)
	}
	return out, rows.Err()
}

func (s *PostgresStore) CreateTournamentRecord(ctx context.Context, t TournamentRecord) error {
	_, err := s.pool.Exec(ctx, `
		INSERT INTO tournaments (id, room_id, pond_id, title, ranking_mode, entry_ticket_cost, entry_gold_cost, max_participants, duration_seconds, status, starts_at, ends_at)
		VALUES ($1, NULLIF($2,''), $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
		ON CONFLICT (id) DO NOTHING
	`, t.ID, t.RoomID, t.PondID, t.Title, t.RankingMode, t.EntryTicketCost, t.EntryGoldCost, t.MaxParticipants, t.DurationSeconds, t.Status, t.StartsAt, t.EndsAt)
	return mapPgError(err)
}

func (s *PostgresStore) RegisterTournamentEntry(ctx context.Context, tournamentID, userID string, station int, entryTxID string) error {
	var stParam, txParam any
	if station >= 1 && station <= 50 {
		stParam = station
	}
	if entryTxID != "" {
		txParam = entryTxID
	}
	_, err := s.pool.Exec(ctx, `
		INSERT INTO tournament_entries (tournament_id, user_id, station_number, entry_tx_id)
		VALUES ($1, $2, $3, $4)
		ON CONFLICT (tournament_id, user_id) DO NOTHING
	`, tournamentID, userID, stParam, txParam)
	return mapPgError(err)
}

func (s *PostgresStore) FinalizeTournamentResults(ctx context.Context, tournamentID string, results []TournamentResultRecord) error {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	_, _ = tx.Exec(ctx, `UPDATE tournaments SET status = 'completed' WHERE id = $1`, tournamentID)
	for _, r := range results {
		tag, err := tx.Exec(ctx, `
			INSERT INTO tournament_results (tournament_id, user_id, final_rank, best_fish_kg, total_weight_kg, total_catch_count, tournament_points, reward_gold, reward_tickets)
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
			ON CONFLICT (tournament_id, user_id) DO NOTHING
		`, tournamentID, r.UserID, r.FinalRank, r.BestFishKg, r.TotalWeightKg, r.TotalCatchCount, r.TournamentPoints, r.RewardGold, r.RewardTickets)
		if err != nil {
			return mapPgError(err)
		}
		// Only increment tournaments_won when this result row is inserted for the first time (idempotent retries!).
		if r.FinalRank == 1 && tag.RowsAffected() > 0 {
			_, _ = tx.Exec(ctx, `UPDATE player_profiles SET tournaments_won = tournaments_won + 1 WHERE user_id = $1`, r.UserID)
			_ = upsertPgAchievement(ctx, tx, r.UserID, "tournament_champion", 1, 1)
		}
	}
	return tx.Commit(ctx)
}

func (s *PostgresStore) UpsertFriendRelation(ctx context.Context, userID, targetUserID, status, initiatedBy string) error {
	if userID == targetUserID {
		return errors.New("cannot add yourself")
	}
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	_, err = tx.Exec(ctx, `
		INSERT INTO friends (user_id, friend_user_id, status, initiated_by)
		VALUES ($1, $2, $3, $4)
		ON CONFLICT (user_id, friend_user_id) DO UPDATE SET status = EXCLUDED.status, updated_at = NOW()
	`, userID, targetUserID, status, initiatedBy)
	if err != nil {
		return mapPgError(err)
	}
	if status != "blocked" {
		_, err = tx.Exec(ctx, `
			INSERT INTO friends (user_id, friend_user_id, status, initiated_by)
			VALUES ($1, $2, $3, $4)
			ON CONFLICT (user_id, friend_user_id) DO UPDATE SET status = EXCLUDED.status, updated_at = NOW()
		`, targetUserID, userID, status, initiatedBy)
		if err != nil {
			return mapPgError(err)
		}
	}
	return tx.Commit(ctx)
}

func (s *PostgresStore) ListFriendRelations(ctx context.Context, userID string) ([]FriendRelationView, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT f.friend_user_id::text, pp.display_name, f.status, f.initiated_by::text, f.updated_at
		FROM friends f
		JOIN player_profiles pp ON pp.user_id = f.friend_user_id
		WHERE f.user_id = $1
		ORDER BY pp.display_name
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]FriendRelationView, 0)
	for rows.Next() {
		var v FriendRelationView
		if err := rows.Scan(&v.FriendUserID, &v.DisplayName, &v.Status, &v.InitiatedBy, &v.UpdatedAt); err != nil {
			return nil, err
		}
		out = append(out, v)
	}
	return out, rows.Err()
}

func (s *PostgresStore) IsBlockedBetween(ctx context.Context, userA, userB string) (bool, error) {
	var exists bool
	err := s.pool.QueryRow(ctx, `
		SELECT EXISTS(
			SELECT 1 FROM friends
			WHERE ((user_id = $1 AND friend_user_id = $2) OR (user_id = $2 AND friend_user_id = $1))
			  AND status = 'blocked'
		)
	`, userA, userB).Scan(&exists)
	return exists, err
}

func (s *PostgresStore) CreateClan(ctx context.Context, clan ClanRecord) (*ClanRecord, error) {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	tagUpper := strings.ToUpper(strings.TrimSpace(clan.Tag))
	var out ClanRecord
	err = tx.QueryRow(ctx, `
		INSERT INTO clans (tag, name, description, emblem_id, leader_user_id, member_count)
		VALUES ($1, $2, $3, COALESCE(NULLIF($4,''),'emblem_carp_gold'), $5, 1)
		RETURNING id::text, tag, name, description, emblem_id, leader_user_id::text, member_count, total_clan_points, created_at
	`, tagUpper, clan.Name, clan.Description, clan.EmblemID, clan.LeaderUserID).Scan(
		&out.ID, &out.Tag, &out.Name, &out.Description, &out.EmblemID, &out.LeaderUserID, &out.MemberCount, &out.TotalClanPoints, &out.CreatedAt,
	)
	if err != nil {
		return nil, mapPgError(err)
	}
	_, err = tx.Exec(ctx, `
		INSERT INTO clan_members (clan_id, user_id, role) VALUES ($1, $2, 'leader')
	`, out.ID, clan.LeaderUserID)
	if err != nil {
		return nil, mapPgError(err)
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	return &out, nil
}

func (s *PostgresStore) JoinClan(ctx context.Context, clanID, userID string) (*ClanRecord, error) {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	_, err = tx.Exec(ctx, `INSERT INTO clan_members (clan_id, user_id, role) VALUES ($1, $2, 'member')`, clanID, userID)
	if err != nil {
		return nil, mapPgError(err)
	}
	var out ClanRecord
	err = tx.QueryRow(ctx, `
		UPDATE clans SET member_count = member_count + 1
		WHERE id = $1 AND member_count < 50
		RETURNING id::text, tag, name, description, emblem_id, leader_user_id::text, member_count, total_clan_points, created_at
	`, clanID).Scan(&out.ID, &out.Tag, &out.Name, &out.Description, &out.EmblemID, &out.LeaderUserID, &out.MemberCount, &out.TotalClanPoints, &out.CreatedAt)
	if err != nil {
		return nil, mapPgError(err)
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	return &out, nil
}

func (s *PostgresStore) LeaveClan(ctx context.Context, userID string) error {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var clanID string
	err = tx.QueryRow(ctx, `DELETE FROM clan_members WHERE user_id = $1 RETURNING clan_id::text`, userID).Scan(&clanID)
	if err != nil {
		return mapPgError(err)
	}
	var remaining int
	if err := tx.QueryRow(ctx, `SELECT COUNT(*) FROM clan_members WHERE clan_id = $1`, clanID).Scan(&remaining); err != nil {
		return mapPgError(err)
	}
	if remaining <= 0 {
		if _, err := tx.Exec(ctx, `DELETE FROM clans WHERE id = $1`, clanID); err != nil {
			return mapPgError(err)
		}
	} else {
		if _, err := tx.Exec(ctx, `UPDATE clans SET member_count = $2 WHERE id = $1`, clanID, remaining); err != nil {
			return mapPgError(err)
		}
	}
	return tx.Commit(ctx)
}

func (s *PostgresStore) GetPlayerClan(ctx context.Context, userID string) (*ClanRecord, string, error) {
	var out ClanRecord
	var role string
	err := s.pool.QueryRow(ctx, `
		SELECT c.id::text, c.tag, c.name, c.description, c.emblem_id, c.leader_user_id::text, c.member_count, c.total_clan_points, c.created_at, cm.role
		FROM clan_members cm
		JOIN clans c ON c.id = cm.clan_id
		WHERE cm.user_id = $1
	`, userID).Scan(&out.ID, &out.Tag, &out.Name, &out.Description, &out.EmblemID, &out.LeaderUserID, &out.MemberCount, &out.TotalClanPoints, &out.CreatedAt, &role)
	if err != nil {
		return nil, "", mapPgError(err)
	}
	return &out, role, nil
}

func (s *PostgresStore) ListClans(ctx context.Context) ([]ClanRecord, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT id::text, tag, name, description, emblem_id, leader_user_id::text, member_count, total_clan_points, created_at
		FROM clans ORDER BY member_count DESC, created_at DESC LIMIT 50
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]ClanRecord, 0)
	for rows.Next() {
		var c ClanRecord
		if err := rows.Scan(&c.ID, &c.Tag, &c.Name, &c.Description, &c.EmblemID, &c.LeaderUserID, &c.MemberCount, &c.TotalClanPoints, &c.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}

func (s *PostgresStore) RecordChatReport(ctx context.Context, rep ChatReportRecord) error {
	_, err := s.pool.Exec(ctx, `
		INSERT INTO chat_reports (reporter_user_id, reported_user_id, room_id, message_excerpt, reason)
		VALUES ($1, $2, NULLIF($3,''), $4, $5)
	`, rep.ReporterUserID, rep.ReportedUserID, rep.RoomID, rep.MessageExcerpt, rep.Reason)
	return mapPgError(err)
}

func (s *PostgresStore) SetUserSuspended(ctx context.Context, userID string, suspended bool, reason string) (*User, error) {
	var u User
	var reasonParam any
	if suspended && strings.TrimSpace(reason) != "" {
		reasonParam = strings.TrimSpace(reason)
	}
	err := s.pool.QueryRow(ctx, `
		UPDATE users
		SET is_suspended = $2, suspension_reason = $3, updated_at = NOW()
		WHERE id = $1
		RETURNING id::text, auth_provider, COALESCE(guest_device_id,''), COALESCE(guest_secret_hash,''), COALESCE(google_sub,''), COALESCE(email,''), COALESCE(refresh_token_hash,''), is_suspended, COALESCE(suspension_reason,''), last_login_at, created_at, updated_at
	`, userID, suspended, reasonParam).Scan(
		&u.ID, &u.AuthProvider, &u.GuestDeviceID, &u.GuestSecretHash, &u.GoogleSub, &u.Email,
		&u.RefreshTokenHash, &u.IsSuspended, &u.SuspensionReason, &u.LastLoginAt, &u.CreatedAt, &u.UpdatedAt,
	)
	if err != nil {
		return nil, mapPgError(err)
	}
	return &u, nil
}

func (s *PostgresStore) ListUsersSummary(ctx context.Context, limit int) ([]AdminUserSummary, error) {
	if limit <= 0 || limit > 200 {
		limit = 100
	}
	rows, err := s.pool.Query(ctx, `
		SELECT u.id::text, COALESCE(pp.display_name,''), u.auth_provider,
		       COALESCE(pp.level,1), COALESCE(pp.xp,0), COALESCE(pp.total_catches,0),
		       COALESCE(pp.heaviest_catch_kg,0)::float8, u.is_suspended, COALESCE(u.suspension_reason,''), u.last_login_at
		FROM users u
		LEFT JOIN player_profiles pp ON pp.user_id = u.id
		ORDER BY u.is_suspended DESC, u.last_login_at DESC
		LIMIT $1
	`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]AdminUserSummary, 0)
	for rows.Next() {
		var r AdminUserSummary
		if err := rows.Scan(&r.UserID, &r.DisplayName, &r.AuthProvider, &r.Level, &r.XP, &r.TotalCatches, &r.HeaviestCatchKg, &r.IsSuspended, &r.SuspensionReason, &r.LastLoginAt); err != nil {
			return nil, err
		}
		out = append(out, r)
	}
	return out, rows.Err()
}

func (s *PostgresStore) ListChatReports(ctx context.Context, limit int) ([]ChatReportRecord, error) {
	if limit <= 0 || limit > 200 {
		limit = 100
	}
	rows, err := s.pool.Query(ctx, `
		SELECT id::text, reporter_user_id::text, reported_user_id::text, COALESCE(room_id,''), message_excerpt, reason, status, created_at
		FROM chat_reports
		ORDER BY (status = 'open') DESC, created_at DESC
		LIMIT $1
	`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]ChatReportRecord, 0)
	for rows.Next() {
		var r ChatReportRecord
		if err := rows.Scan(&r.ID, &r.ReporterUserID, &r.ReportedUserID, &r.RoomID, &r.MessageExcerpt, &r.Reason, &r.Status, &r.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, r)
	}
	return out, rows.Err()
}

func (s *PostgresStore) ResolveChatReport(ctx context.Context, reportID, status string) error {
	result, err := s.pool.Exec(ctx, "UPDATE chat_reports SET status=$2 WHERE id=$1", reportID, status)
	if err != nil {
		return mapPgError(err)
	}
	if result.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (s *PostgresStore) RecordVerifiedPurchase(ctx context.Context, p PurchaseRecord, grantMut *CurrencyMutation) (*PurchaseRecord, *Currencies, error) {
	var existing PurchaseRecord
	err := s.purchaseDB(ctx).QueryRow(ctx, `
		SELECT id::text, user_id::text, store_provider, product_sku, external_order_id, amount_minor_units, currency_code, status, COALESCE(grant_tx_id::text,''), created_at
		FROM purchases WHERE external_order_id = $1
	`, p.ExternalOrderID).Scan(&existing.ID, &existing.UserID, &existing.StoreProvider, &existing.ProductSKU, &existing.ExternalOrderID, &existing.AmountMinorUnits, &existing.CurrencyCode, &existing.Status, &existing.GrantTxID, &existing.CreatedAt)
	if err == nil {
		if existing.UserID != p.UserID || existing.ProductSKU != p.ProductSKU {
			return nil, nil, ErrConflict
		}
		existing.IdempotentReplay = true
		_, curr, errC := s.GetProfileAndCurrencies(ctx, p.UserID)
		return &existing, curr, errC
	}

	if !errors.Is(err, pgx.ErrNoRows) {
		return nil, nil, mapPgError(err)
	}
	var grantTxID any
	var curr *Currencies
	if grantMut != nil {
		txRec, c, errG := s.ApplyCurrencyMutation(ctx, *grantMut)
		if errG != nil {
			return nil, nil, errG
		}
		grantTxID = txRec.ID
		curr = c
	} else {
		_, c, errC := s.GetProfileAndCurrencies(ctx, p.UserID)
		if errC != nil {
			return nil, nil, errC
		}
		curr = c
	}

	var out PurchaseRecord
	err = s.purchaseDB(ctx).QueryRow(ctx, `
		INSERT INTO purchases (user_id, store_provider, product_sku, external_order_id, purchase_token_hash, amount_minor_units, currency_code, status, grant_tx_id, fulfilled_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, 'fulfilled', $8, NOW())
		RETURNING id::text, user_id::text, store_provider, product_sku, external_order_id, amount_minor_units, currency_code, status, COALESCE(grant_tx_id::text,''), created_at
	`, p.UserID, p.StoreProvider, p.ProductSKU, p.ExternalOrderID, p.PurchaseTokenHash, p.AmountMinorUnits, p.CurrencyCode, grantTxID).Scan(
		&out.ID, &out.UserID, &out.StoreProvider, &out.ProductSKU, &out.ExternalOrderID, &out.AmountMinorUnits, &out.CurrencyCode, &out.Status, &out.GrantTxID, &out.CreatedAt,
	)
	if err != nil {
		return nil, nil, mapPgError(err)
	}
	return &out, curr, nil
}

func (s *PostgresStore) LoadRetentionState(ctx context.Context, userID string) (*RetentionStateRecord, error) {
	var rec RetentionStateRecord
	var rawClaimed []byte
	err := s.pool.QueryRow(ctx, `
		SELECT user_id::text, last_checkin_date, streak_day, quest_date, catch_count, craft_count, heavy_catch_count, claimed_quests
		FROM player_daily_retention
		WHERE user_id = $1
	`, userID).Scan(&rec.UserID, &rec.LastCheckInDate, &rec.StreakDay, &rec.QuestDate, &rec.CatchCount, &rec.CraftCount, &rec.HeavyCatchCount, &rawClaimed)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, ErrNotFound
		}
		return nil, mapPgError(err)
	}
	rec.ClaimedQuests = make(map[string]bool)
	_ = json.Unmarshal(rawClaimed, &rec.ClaimedQuests)
	return &rec, nil
}

func (s *PostgresStore) SaveRetentionState(ctx context.Context, rec RetentionStateRecord) error {
	claimed := rec.ClaimedQuests
	if claimed == nil {
		claimed = map[string]bool{}
	}
	rawClaimed, err := json.Marshal(claimed)
	if err != nil {
		return err
	}
	_, err = s.pool.Exec(ctx, `
		INSERT INTO player_daily_retention (user_id, last_checkin_date, streak_day, quest_date, catch_count, craft_count, heavy_catch_count, claimed_quests, updated_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8::jsonb, NOW())
		ON CONFLICT (user_id) DO UPDATE SET
			last_checkin_date = EXCLUDED.last_checkin_date,
			streak_day        = EXCLUDED.streak_day,
			quest_date        = EXCLUDED.quest_date,
			catch_count       = EXCLUDED.catch_count,
			craft_count       = EXCLUDED.craft_count,
			heavy_catch_count = EXCLUDED.heavy_catch_count,
			claimed_quests    = EXCLUDED.claimed_quests,
			updated_at        = NOW()
	`, rec.UserID, rec.LastCheckInDate, rec.StreakDay, rec.QuestDate, rec.CatchCount, rec.CraftCount, rec.HeavyCatchCount, string(rawClaimed))
	return mapPgError(err)
}

func (s *PostgresStore) LoadAdTicketState(ctx context.Context, userID string) (*AdTicketStateRecord, error) {
	var rec AdTicketStateRecord
	err := s.purchaseDB(ctx).QueryRow(ctx, `
		SELECT user_id::text, utc_date, watched_toward_next, tickets_earned_today, double_catch, free_repair, double_daily, emergency_bait
		FROM player_ad_ticket_progress
		WHERE user_id = $1
	`, userID).Scan(&rec.UserID, &rec.UTCDate, &rec.WatchedTowardNext, &rec.TicketsEarnedToday, &rec.DoubleCatch, &rec.FreeRepair, &rec.DoubleDaily, &rec.EmergencyBait)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, ErrNotFound
		}
		return nil, mapPgError(err)
	}
	return &rec, nil
}

func (s *PostgresStore) SaveAdTicketState(ctx context.Context, rec AdTicketStateRecord) error {
	_, err := s.purchaseDB(ctx).Exec(ctx, `
		INSERT INTO player_ad_ticket_progress (user_id, utc_date, watched_toward_next, tickets_earned_today, double_catch, free_repair, double_daily, emergency_bait, updated_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, NOW())
		ON CONFLICT (user_id) DO UPDATE SET
			utc_date             = EXCLUDED.utc_date,
			watched_toward_next  = EXCLUDED.watched_toward_next,
			tickets_earned_today = EXCLUDED.tickets_earned_today,
			double_catch=EXCLUDED.double_catch, free_repair=EXCLUDED.free_repair,
          double_daily=EXCLUDED.double_daily, emergency_bait=EXCLUDED.emergency_bait,
          updated_at = NOW()
	`, rec.UserID, rec.UTCDate, rec.WatchedTowardNext, rec.TicketsEarnedToday, rec.DoubleCatch, rec.FreeRepair, rec.DoubleDaily, rec.EmergencyBait)
	return mapPgError(err)
}

func (s *PostgresStore) HasPurchaseOrder(ctx context.Context, externalOrderID string) (bool, error) {
	var exists bool
	err := s.purchaseDB(ctx).QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM purchases WHERE external_order_id = $1)`, externalOrderID).Scan(&exists)
	if err != nil {
		return false, mapPgError(err)
	}
	return exists, nil
}

func (s *PostgresStore) UpdatePlayerProfileDisplay(ctx context.Context, userID, displayName, avatarID string) (*PlayerProfile, error) {
	cleanName := strings.TrimSpace(displayName)
	cleanAv := strings.TrimSpace(avatarID)
	_, err := s.pool.Exec(ctx, `
		UPDATE player_profiles
		SET display_name = CASE WHEN $2 <> '' THEN $2 ELSE display_name END,
		    avatar_id    = CASE WHEN $3 <> '' THEN $3 ELSE avatar_id END,
		    updated_at   = NOW()
		WHERE user_id = $1
	`, userID, cleanName, cleanAv)
	if err != nil {
		return nil, mapPgError(err)
	}
	p, _, err := s.GetProfileAndCurrencies(ctx, userID)
	return p, err
}

func (s *PostgresStore) UpdateCharacterAppearance(ctx context.Context, userID, gender, hairstyle, hairColor, skinTone string, wearCap bool) (*PlayerProfile, error) {
	_, err := s.pool.Exec(ctx, `
		UPDATE player_profiles
		SET gender     = CASE WHEN $2 <> '' THEN $2 ELSE gender END,
		    hairstyle  = CASE WHEN $3 <> '' THEN $3 ELSE hairstyle END,
		    hair_color = CASE WHEN $4 <> '' THEN $4 ELSE hair_color END,
		    skin_tone  = CASE WHEN $5 <> '' THEN $5 ELSE skin_tone END,
		    wear_cap   = $6,
		    updated_at = NOW()
		WHERE user_id = $1
	`, userID, gender, hairstyle, hairColor, skinTone, wearCap)
	if err != nil {
		return nil, mapPgError(err)
	}
	p, _, err := s.GetProfileAndCurrencies(ctx, userID)
	return p, err
}

func (s *PostgresStore) ListGlobalLeaderboard(ctx context.Context, limit int) ([]GlobalRankEntry, error) {
	if limit <= 0 || limit > 100 {
		limit = 50
	}
	rows, err := s.pool.Query(ctx, `
		SELECT pp.user_id::text, pp.display_name, pp.avatar_id, COALESCE(cl.tag, ''), pp.level, pp.xp,
		       pp.total_catches, pp.heaviest_catch_kg::float8, pp.tournaments_won
		FROM player_profiles pp
		LEFT JOIN clan_members cm ON cm.user_id = pp.user_id
		LEFT JOIN clans cl ON cl.id = cm.clan_id
		ORDER BY pp.heaviest_catch_kg DESC, pp.total_catches DESC, pp.xp DESC, pp.user_id ASC
		LIMIT $1
	`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]GlobalRankEntry, 0)
	rank := 0
	for rows.Next() {
		rank++
		var e GlobalRankEntry
		e.Rank = rank
		if err := rows.Scan(&e.UserID, &e.DisplayName, &e.AvatarID, &e.ClanTag, &e.Level, &e.XP, &e.TotalCatches, &e.HeaviestCatchKg, &e.TournamentsWon); err != nil {
			return nil, err
		}
		e.RankTier = ComputeSeasonRankTier(e.HeaviestCatchKg, e.TotalCatches, e.XP)
		out = append(out, e)
	}
	return out, rows.Err()
}

func (s *PostgresStore) ListPondBestCatches(ctx context.Context) ([]PondRecordRow, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT DISTINCT ON (cr.pond_id)
			cr.pond_id,
			COALESCE(pp.display_name, 'Pemancing'),
			cr.species_name,
			cr.weight_kg::float8,
			COALESCE(fh.station_number, 0),
			EXTRACT(EPOCH FROM cr.caught_at)::bigint
		FROM catch_records cr
		LEFT JOIN fishing_history fh ON fh.encounter_id = cr.encounter_id
		LEFT JOIN player_profiles pp ON pp.user_id = cr.user_id
		WHERE cr.is_valid_catch = TRUE AND cr.pond_id <> ''
		ORDER BY cr.pond_id, cr.weight_kg DESC, cr.caught_at ASC
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]PondRecordRow, 0)
	for rows.Next() {
		var r PondRecordRow
		if err := rows.Scan(&r.PondID, &r.HolderName, &r.SpeciesName, &r.WeightKg, &r.StationID, &r.UpdatedUnix); err != nil {
			return nil, err
		}
		out = append(out, r)
	}
	return out, rows.Err()
}

func (s *PostgresStore) ListSeasonPassClaims(ctx context.Context, userID, seasonID string) ([]SeasonPassClaim, error) {
	rows, err := s.pool.Query(ctx, `
		SELECT user_id::text, season_id, tier, track
		FROM player_season_pass_claims
		WHERE user_id = $1 AND season_id = $2
		ORDER BY tier ASC, track ASC
	`, userID, seasonID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]SeasonPassClaim, 0)
	for rows.Next() {
		var c SeasonPassClaim
		if err := rows.Scan(&c.UserID, &c.SeasonID, &c.Tier, &c.Track); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}

func (s *PostgresStore) RecordSeasonPassClaim(ctx context.Context, userID, seasonID string, tier int, track string) (bool, error) {
	tag, err := s.pool.Exec(ctx, `
		INSERT INTO player_season_pass_claims (user_id, season_id, tier, track)
		VALUES ($1, $2, $3, $4)
		ON CONFLICT (user_id, season_id, tier, track) DO NOTHING
	`, userID, seasonID, tier, track)
	if err != nil {
		return false, mapPgError(err)
	}
	return tag.RowsAffected() > 0, nil
}

func (s *PostgresStore) ListClanWarStandings(ctx context.Context, limit int) ([]ClanWarEntry, error) {
	if limit <= 0 || limit > 50 {
		limit = 25
	}
	rows, err := s.pool.Query(ctx, `
		SELECT cl.id::text,
		       cl.tag,
		       cl.name,
		       GREATEST(cl.member_count, COUNT(cm.user_id)::int) AS members,
		       (cl.total_clan_points + COALESCE(SUM(pp.xp / 10 + pp.total_catches * 15), 0))::bigint AS war_pts,
		       COALESCE(SUM(pp.total_catches), 0)::int AS total_catches,
		       COALESCE(MAX(pp.heaviest_catch_kg), 0)::float8 AS heaviest_kg
		FROM clans cl
		LEFT JOIN clan_members cm ON cm.clan_id = cl.id
		LEFT JOIN player_profiles pp ON pp.user_id = cm.user_id
		GROUP BY cl.id, cl.tag, cl.name, cl.member_count, cl.total_clan_points
		ORDER BY war_pts DESC, heaviest_kg DESC, cl.id ASC
		LIMIT $1
	`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]ClanWarEntry, 0)
	rank := 0
	for rows.Next() {
		rank++
		var e ClanWarEntry
		e.Rank = rank
		if err := rows.Scan(&e.ClanID, &e.Tag, &e.Name, &e.MemberCount, &e.WarPoints, &e.TotalCatches, &e.HeaviestCatchKg); err != nil {
			return nil, err
		}
		out = append(out, e)
	}
	return out, rows.Err()
}

// CraftBaitAtomic deducts ingredients, adds prepared_bait, and saves bait_recipes inside a single PostgreSQL transaction (B04).
func (s *PostgresStore) CraftBaitAtomic(ctx context.Context, userID string, ingredients map[string]int, baitItemID string, batchQty int, affinity map[string]float64, rec BaitRecipe) (*InventoryStack, *BaitRecipe, error) {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	for ingID, qty := range ingredients {
		if qty <= 0 {
			continue
		}
		var cur int
		err := tx.QueryRow(ctx, `
			SELECT quantity FROM player_inventory
			WHERE user_id = $1 AND item_type = 'bait_ingredient' AND item_id = $2
			FOR UPDATE
		`, userID, ingID).Scan(&cur)
		if err != nil || cur < qty {
			return nil, nil, ErrInsufficientFunds
		}
		if _, err := tx.Exec(ctx, `
			UPDATE player_inventory SET quantity = quantity - $3, updated_at = NOW()
			WHERE user_id = $1 AND item_type = 'bait_ingredient' AND item_id = $2
		`, userID, ingID, qty); err != nil {
			return nil, nil, mapPgError(err)
		}
	}

	rawAff, _ := json.Marshal(affinity)
	if len(affinity) == 0 {
		rawAff = []byte("{}")
	}
	var crafted InventoryStack
	err = tx.QueryRow(ctx, `
		INSERT INTO player_inventory (user_id, item_type, item_id, quantity, metadata, updated_at)
		VALUES ($1, 'prepared_bait', $2, $3, $4::jsonb, NOW())
		ON CONFLICT (user_id, item_type, item_id) DO UPDATE SET
			quantity = player_inventory.quantity + EXCLUDED.quantity,
			metadata = EXCLUDED.metadata,
			updated_at = NOW()
		RETURNING user_id::text, item_type, item_id, quantity, updated_at
	`, userID, baitItemID, batchQty, string(rawAff)).Scan(&crafted.UserID, &crafted.ItemType, &crafted.ItemID, &crafted.Quantity, &crafted.UpdatedAt)
	if err != nil {
		return nil, nil, mapPgError(err)
	}
	crafted.Affinity = affinity

	rawIng, _ := json.Marshal(rec.IngredientRatios)
	if rec.LiquidRatio <= 0 {
		rec.LiquidRatio = 0.50
	}
	if rec.KneadLevel <= 0 {
		rec.KneadLevel = 0.55
	}
	if rec.BaitSize == "" {
		rec.BaitSize = "medium"
	}
	if strings.TrimSpace(rec.BaitItemID) == "" {
		rec.BaitItemID = baitItemID
	}
	var outRec BaitRecipe
	var storedIng []byte
	err = tx.QueryRow(ctx, `
		INSERT INTO bait_recipes (
			user_id, bait_item_id, recipe_name, ingredients_json, target_species,
			liquid_ratio, knead_level, firmness, bait_size, texture_class, aroma_label, quality_tier, times_crafted
		)
		VALUES ($1, $2, $3, $4::jsonb, $5, $6, $7, $8, $9, $10, $11, $12, $13)
		ON CONFLICT (user_id, bait_item_id) DO UPDATE SET
			recipe_name = EXCLUDED.recipe_name,
			ingredients_json = EXCLUDED.ingredients_json,
			target_species = EXCLUDED.target_species,
			liquid_ratio = EXCLUDED.liquid_ratio,
			knead_level = EXCLUDED.knead_level,
			firmness = EXCLUDED.firmness,
			bait_size = EXCLUDED.bait_size,
			texture_class = EXCLUDED.texture_class,
			aroma_label = EXCLUDED.aroma_label,
			quality_tier = EXCLUDED.quality_tier,
			times_crafted = bait_recipes.times_crafted + EXCLUDED.times_crafted,
			updated_at = NOW()
		RETURNING id::text, user_id::text, COALESCE(bait_item_id,''), recipe_name, ingredients_json, COALESCE(target_species,''),
		          liquid_ratio::float8, knead_level::float8, firmness::float8, COALESCE(bait_size,'medium'),
		          COALESCE(texture_class,'soft_dough'), COALESCE(aroma_label,''), COALESCE(quality_tier,'average'),
		          times_crafted, created_at
	`, userID, rec.BaitItemID, rec.RecipeName, string(rawIng), rec.TargetSpecies,
		rec.LiquidRatio, rec.KneadLevel, rec.Firmness, rec.BaitSize, rec.TextureClass, rec.AromaLabel, rec.QualityTier, rec.TimesCrafted).Scan(
		&outRec.ID, &outRec.UserID, &outRec.BaitItemID, &outRec.RecipeName, &storedIng, &outRec.TargetSpecies,
		&outRec.LiquidRatio, &outRec.KneadLevel, &outRec.Firmness, &outRec.BaitSize,
		&outRec.TextureClass, &outRec.AromaLabel, &outRec.QualityTier,
		&outRec.TimesCrafted, &outRec.CreatedAt,
	)
	if err != nil {
		return nil, nil, mapPgError(err)
	}
	_ = json.Unmarshal(storedIng, &outRec.IngredientRatios)

	if err := tx.Commit(ctx); err != nil {
		return nil, nil, err
	}
	return &crafted, &outRec, nil
}

func (s *PostgresStore) EnqueueTournamentPayouts(ctx context.Context, items []TournamentPayoutOutboxItem) error {
	if len(items) == 0 {
		return nil
	}
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	for _, it := range items {
		if it.IdempotencyKey == "" || it.Delta <= 0 {
			continue
		}
		if _, err := tx.Exec(ctx, `
			INSERT INTO tournament_payout_outbox (idempotency_key, tournament_id, user_id, currency_type, delta, status)
			VALUES ($1, $2, $3, $4, $5, 'pending')
			ON CONFLICT (idempotency_key) DO NOTHING
		`, it.IdempotencyKey, it.TournamentID, it.UserID, string(it.Currency), it.Delta); err != nil {
			return mapPgError(err)
		}
	}
	return tx.Commit(ctx)
}

func (s *PostgresStore) DrainPendingTournamentPayouts(ctx context.Context, limit int) (int, int, error) {
	if limit <= 0 {
		limit = 100
	}
	rows, err := s.pool.Query(ctx, `
		SELECT idempotency_key, tournament_id, user_id::text, currency_type, delta
		FROM tournament_payout_outbox
		WHERE status = 'pending'
		ORDER BY created_at ASC
		LIMIT $1
	`, limit)
	if err != nil {
		return 0, 0, mapPgError(err)
	}
	pending := make([]TournamentPayoutOutboxItem, 0)
	for rows.Next() {
		var it TournamentPayoutOutboxItem
		var cStr string
		if err := rows.Scan(&it.IdempotencyKey, &it.TournamentID, &it.UserID, &cStr, &it.Delta); err != nil {
			rows.Close()
			return 0, 0, err
		}
		it.Currency = CurrencyType(cStr)
		pending = append(pending, it)
	}
	rows.Close()

	delivered := 0
	for _, it := range pending {
		_, _, errM := s.ApplyCurrencyMutation(ctx, CurrencyMutation{
			UserID:         it.UserID,
			IdempotencyKey: it.IdempotencyKey,
			Currency:       it.Currency,
			Delta:          it.Delta,
			Reason:         "tournament_prize",
			ReferenceType:  "tournament",
			ReferenceID:    it.TournamentID,
		})
		if errM != nil {
			_, _ = s.pool.Exec(ctx, `
				UPDATE tournament_payout_outbox SET attempts = attempts + 1, last_error = $2 WHERE idempotency_key = $1
			`, it.IdempotencyKey, errM.Error())
			continue
		}
		_, _ = s.pool.Exec(ctx, `
			UPDATE tournament_payout_outbox SET status = 'delivered', attempts = attempts + 1, delivered_at = NOW(), last_error = ''
			WHERE idempotency_key = $1
		`, it.IdempotencyKey)
		delivered++
	}
	var rem int
	_ = s.pool.QueryRow(ctx, `SELECT COUNT(*) FROM tournament_payout_outbox WHERE status = 'pending'`).Scan(&rem)
	return delivered, rem, nil
}
