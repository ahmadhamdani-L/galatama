-- Rollback Migration 0009: Audit Integrity Fixes

BEGIN;

ALTER TABLE bait_recipes
    DROP CONSTRAINT IF EXISTS bait_recipes_user_id_bait_item_id_key;

DELETE FROM bait_recipes a
USING bait_recipes b
WHERE a.user_id = b.user_id
  AND a.recipe_name = b.recipe_name
  AND a.ctid < b.ctid;

ALTER TABLE bait_recipes
    ADD CONSTRAINT bait_recipes_user_id_recipe_name_key
    UNIQUE (user_id, recipe_name);

DROP INDEX IF EXISTS idx_catch_records_pond_valid_weight;

ALTER TABLE catch_records
    DROP COLUMN IF EXISTS is_valid_catch,
    DROP COLUMN IF EXISTS hook_location,
    DROP COLUMN IF EXISTS species_name;

ALTER TABLE fishing_history
    DROP CONSTRAINT IF EXISTS fishing_history_outcome_check;

DELETE FROM fishing_history
WHERE outcome NOT IN ('no_bite', 'missed_hook', 'line_snapped', 'hook_pulled', 'escaped', 'landed');

ALTER TABLE fishing_history
    ADD CONSTRAINT fishing_history_outcome_check
    CHECK (outcome IN ('no_bite', 'missed_hook', 'line_snapped', 'hook_pulled', 'escaped', 'landed'));

COMMIT;
