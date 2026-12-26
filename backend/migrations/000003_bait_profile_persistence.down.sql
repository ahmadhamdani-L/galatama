BEGIN;

DROP INDEX IF EXISTS idx_bait_recipes_user_item;

ALTER TABLE bait_recipes
    DROP COLUMN IF EXISTS quality_tier,
    DROP COLUMN IF EXISTS aroma_label,
    DROP COLUMN IF EXISTS texture_class,
    DROP COLUMN IF EXISTS bait_size,
    DROP COLUMN IF EXISTS firmness,
    DROP COLUMN IF EXISTS knead_level,
    DROP COLUMN IF EXISTS liquid_ratio,
    DROP COLUMN IF EXISTS bait_item_id;

COMMIT;
