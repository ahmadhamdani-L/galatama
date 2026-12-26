-- ============================================================================
-- GALATAMA INDONESIA ONLINE - MIGRATION 0003
-- Persist Full Bait Physics & Chemistry Parameters Across Server Restarts
-- ============================================================================

BEGIN;

ALTER TABLE bait_recipes
    ADD COLUMN IF NOT EXISTS bait_item_id VARCHAR(64) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS liquid_ratio NUMERIC(4,2) NOT NULL DEFAULT 0.50,
    ADD COLUMN IF NOT EXISTS knead_level NUMERIC(4,2) NOT NULL DEFAULT 0.55,
    ADD COLUMN IF NOT EXISTS firmness NUMERIC(4,2) NOT NULL DEFAULT 0.54,
    ADD COLUMN IF NOT EXISTS bait_size VARCHAR(16) NOT NULL DEFAULT 'medium',
    ADD COLUMN IF NOT EXISTS texture_class VARCHAR(32) NOT NULL DEFAULT 'soft_dough',
    ADD COLUMN IF NOT EXISTS aroma_label VARCHAR(64) NOT NULL DEFAULT 'Gurih Manis',
    ADD COLUMN IF NOT EXISTS quality_tier VARCHAR(24) NOT NULL DEFAULT 'average';

CREATE INDEX IF NOT EXISTS idx_bait_recipes_user_item ON bait_recipes(user_id, bait_item_id);

COMMIT;
