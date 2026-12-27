-- ============================================================================
-- GALATAMA INDONESIA ONLINE - MIGRATION 0002
-- Seed Full Gear/Cosmetic/Bait Catalogs, Equipped Bait Column & Moderation Table
-- ============================================================================

BEGIN;

ALTER TABLE player_profiles
    ADD COLUMN IF NOT EXISTS equipped_bait_id VARCHAR(64) NOT NULL DEFAULT 'bait_pelet_standar';

CREATE TABLE IF NOT EXISTS chat_reports (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    reporter_user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    reported_user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    room_id             VARCHAR(64),
    message_excerpt     VARCHAR(200) NOT NULL,
    reason              VARCHAR(64) NOT NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_chat_reports_reported ON chat_reports(reported_user_id, created_at DESC);

-- Full Galatama Equipment & Cosmetic Catalog
INSERT INTO equipment (id, category, name, rarity, min_level, gold_price, diamond_price, max_tension_kg, cast_distance_m, drag_smoothness, durability_max, stats_json)
VALUES
    ('rod_bamboo_starter', 'rod', 'Joran Galatama Pemula 180cm', 'common', 1, 0, 0, 6.50, 20.00, 0.720, 100, '{}'::jsonb),
    ('rod_carbon_subang', 'rod', 'Joran Carbon Subang Pro 210cm', 'rare', 2, 450, 0, 11.50, 25.00, 0.840, 150, '{}'::jsonb),
    ('rod_titan_babon', 'rod', 'Joran Titan Master Babon 240cm', 'legendary', 4, 1500, 40, 17.50, 28.00, 0.940, 250, '{}'::jsonb),
    ('reel_spin_1000', 'reel', 'Reel Putar Seri 1000', 'common', 1, 0, 0, 6.00, 20.00, 0.750, 100, '{}'::jsonb),
    ('reel_baitcast_3000', 'reel', 'Reel Galatama Precision 3000', 'rare', 2, 400, 0, 12.00, 24.00, 0.880, 150, '{}'::jsonb),
    ('reel_tournament_5000', 'reel', 'Reel Master Tournament 5000', 'legendary', 4, 1400, 35, 18.00, 27.00, 0.960, 250, '{}'::jsonb),
    ('line_mono_6lb', 'line', 'Senar Monofilament 6lb', 'common', 1, 0, 0, 5.80, 20.00, 0.780, 100, '{}'::jsonb),
    ('line_pe2_braid', 'line', 'Senar Braided PE 2.0 Anti-Putus', 'rare', 2, 300, 0, 11.80, 24.00, 0.860, 140, '{}'::jsonb),
    ('line_fluorocarbon_pro', 'line', 'Senar Fluorocarbon Babon 30lb', 'epic', 3, 900, 20, 17.00, 26.00, 0.930, 200, '{}'::jsonb),
    ('hook_carbon_s6', 'hook', 'Kail Tunggal Barbless #6 (Sah Galatama)', 'common', 1, 0, 0, 7.00, 20.00, 0.800, 100, '{"hook_type":"single_barbless","hook_size":"6","barbless":"true","max_hooks":"1"}'::jsonb),
    ('hook_owner_babon', 'hook', 'Kail Baja Barbless Indukan #2', 'rare', 2, 250, 0, 14.50, 22.00, 0.910, 160, '{"hook_type":"single_barbless","hook_size":"2","barbless":"true","max_hooks":"1"}'::jsonb),
    ('hook_rangkaian_ganda', 'hook', 'Rangkaian 2 Kail Ganda #4 (Khusus Harian)', 'uncommon', 1, 120, 0, 10.50, 20.00, 0.850, 130, '{"hook_type":"double_rig","hook_size":"4","barbless":"true","max_hooks":"2"}'::jsonb),
    ('hook_garong_barbed', 'hook', 'Kail Garong Treble Beruit #1 (Ilegal Galatama)', 'common', 1, 80, 0, 16.00, 18.00, 0.700, 120, '{"hook_type":"treble_barbed","hook_size":"1","barbless":"false","max_hooks":"3"}'::jsonb),
    ('skin_angler_jacket_blue', 'cosmetic', 'Jaket Pemancing Biru Standar', 'common', 1, 0, 0, 0, 0, 0, 100, '{"slot":"skin"}'::jsonb),
    ('skin_angler_batik_gold', 'cosmetic', 'Rompi Batik Juara Galatama', 'epic', 1, 800, 25, 0, 0, 0, 100, '{"slot":"skin"}'::jsonb),
    ('hat_cap_galatama', 'cosmetic', 'Topi Galatama Klasik', 'common', 1, 0, 0, 0, 0, 0, 100, '{"slot":"hat"}'::jsonb),
    ('hat_caping_sunda', 'cosmetic', 'Caping Bambu Nusantara', 'rare', 1, 350, 10, 0, 0, 0, 100, '{"slot":"hat"}'::jsonb)
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    gold_price = EXCLUDED.gold_price,
    diamond_price = EXCLUDED.diamond_price,
    max_tension_kg = EXCLUDED.max_tension_kg,
    cast_distance_m = EXCLUDED.cast_distance_m,
    drag_smoothness = EXCLUDED.drag_smoothness,
    stats_json = EXCLUDED.stats_json;

-- Expand ingredient_type check constraint for authentic Indonesian Galatama bait categories
ALTER TABLE bait_ingredients DROP CONSTRAINT IF EXISTS bait_ingredients_ingredient_type_check;
ALTER TABLE bait_ingredients ADD CONSTRAINT bait_ingredients_ingredient_type_check CHECK (
    ingredient_type IN (
        'base_pellet', 'essence_aroma', 'protein_booster', 'secret_attractant',
        'binder_flour', 'grain_sweet', 'sweet_aroma', 'meat_protein',
        'fish_protein', 'nut_aroma', 'creamy_base'
    )
);

-- Authentic Indonesian Galatama Bait Ingredients
INSERT INTO bait_ingredients (id, name, ingredient_type, gold_price, aroma_profile, species_affinity)
VALUES
    ('ing_pelet_halus', 'Pelet', 'base_pellet', 50, '{"gurih":0.75,"amis":0.35}'::jsonb, '{"lele_master":1.18,"ikan_mas":1.14,"patin":1.10,"bawal":1.12}'::jsonb),
    ('ing_tepung_pengikat', 'Tepung', 'binder_flour', 30, '{"netral":0.80}'::jsonb, '{"ikan_mas":1.08,"ikan_mas_babon":1.10,"lele_master":1.06,"bawal":1.08}'::jsonb),
    ('ing_essen_lele', 'Essen Lele', 'essence_aroma', 80, '{"amis":0.95,"gurih":0.70}'::jsonb, '{"lele_master":1.38,"bawal":1.26,"patin":1.20}'::jsonb),
    ('ing_kroto_kristal', 'Kroto', 'protein_booster', 60, '{"protein":0.95}'::jsonb, '{"ikan_mas_babon":1.35,"ikan_mas":1.24}'::jsonb),
    ('ing_jagung_manis', 'Jagung', 'grain_sweet', 40, '{"manis":0.85}'::jsonb, '{"ikan_mas_babon":1.26,"ikan_mas":1.18,"bawal":1.20,"patin":1.16}'::jsonb),
    ('ing_vanili_wangi', 'Vanili', 'sweet_aroma', 40, '{"wangi":0.92,"manis":0.70}'::jsonb, '{"lele_master":1.20,"bawal":1.22,"ikan_mas_babon":1.24,"patin":1.22}'::jsonb),
    ('ing_pelet_super', 'Pelet Super Indukan', 'base_pellet', 75, '{"gurih":0.9,"protein":0.8}'::jsonb, '{"ikan_mas_babon":1.25,"bawal":1.15,"lele_master":1.22}'::jsonb),
    ('ing_essen_pandan', 'Essen Pandan Wangi', 'essence_aroma', 60, '{"wangi":0.95}'::jsonb, '{"ikan_mas_babon":1.30,"patin":1.25}'::jsonb),
    ('ing_essen_tenggiri', 'Essen Tenggiri Amis', 'essence_aroma', 65, '{"amis":0.95}'::jsonb, '{"lele_master":1.35,"bawal":1.25}'::jsonb),
    ('ing_attractant_raja', 'Attractant Raja Empang', 'secret_attractant', 150, '{"feromon":1.0}'::jsonb, '{"ikan_mas_babon":1.45,"patin":1.40,"lele_master":1.35}'::jsonb)
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    gold_price = EXCLUDED.gold_price,
    aroma_profile = EXCLUDED.aroma_profile,
    species_affinity = EXCLUDED.species_affinity;

COMMIT;
