-- ============================================================================
-- GALATAMA INDONESIA ONLINE - MIGRATION 0009
-- Release Audit Integrity Fixes:
--   B10: Expand fishing_history outcome check + add catch_records metadata
--   B11: Enable ListPondBestCatches species_name & is_valid_catch queries
--   B12: Key bait_recipes by (user_id, bait_item_id) so distinct recipes with
--        the same display name never overwrite each other's chemistry
-- ============================================================================

BEGIN;

-- 1. Expand fishing_history.outcome CHECK constraint to cover all live outcomes
ALTER TABLE fishing_history
    DROP CONSTRAINT IF EXISTS fishing_history_outcome_check;

ALTER TABLE fishing_history
    ADD CONSTRAINT fishing_history_outcome_check
    CHECK (outcome IN (
        'no_bite',
        'missed_hook',
        'line_snapped',
        'rod_snapped',
        'hook_pulled',
        'hook_slipped',
        'escaped',
        'foul_hooked',
        'bait_dissolved',
        'rejected_bait',
        'landed'
    ));

-- 2. Add species_name, hook_location, and is_valid_catch to catch_records
ALTER TABLE catch_records
    ADD COLUMN IF NOT EXISTS species_name VARCHAR(64) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS hook_location VARCHAR(24) NOT NULL DEFAULT 'mouth',
    ADD COLUMN IF NOT EXISTS is_valid_catch BOOLEAN NOT NULL DEFAULT TRUE;

CREATE INDEX IF NOT EXISTS idx_catch_records_pond_valid_weight
    ON catch_records(pond_id, weight_kg DESC)
    WHERE is_valid_catch = TRUE;

-- 3. Key bait_recipes by (user_id, bait_item_id) instead of (user_id, recipe_name)
UPDATE bait_recipes
SET bait_item_id = 'bait_legacy_' || id::text
WHERE bait_item_id = '' OR bait_item_id IS NULL;

ALTER TABLE bait_recipes
    DROP CONSTRAINT IF EXISTS bait_recipes_user_id_recipe_name_key;

ALTER TABLE bait_recipes
    ADD CONSTRAINT bait_recipes_user_id_bait_item_id_key
    UNIQUE (user_id, bait_item_id);

COMMIT;
