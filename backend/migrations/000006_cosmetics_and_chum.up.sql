-- ============================================================================
-- GALATAMA INDONESIA ONLINE - MIGRATION 0006
-- Expanded Prestige Cosmetics (Non-P2W Skins, Hats & Starlights)
-- ============================================================================

BEGIN;

ALTER TABLE player_profiles
    ADD COLUMN IF NOT EXISTS starlight_cosmetic VARCHAR(64) NOT NULL DEFAULT 'starlight_green';

INSERT INTO equipment (id, category, name, rarity, min_level, gold_price, diamond_price, max_tension_kg, cast_distance_m, drag_smoothness, durability_max, stats_json) VALUES
    ('skin_jersey_merah_putih', 'cosmetic', 'Jersey Garuda Merah Putih', 'rare', 1, 650, 18, 0, 0, 0, 100, '{"slot":"skin","skin_id":"jersey_merah_putih"}'::jsonb),
    ('skin_hoodie_malam_neon', 'cosmetic', 'Hoodie Galatama Malam Neon', 'epic', 2, 1100, 32, 0, 0, 0, 100, '{"slot":"skin","skin_id":"hoodie_malam_neon"}'::jsonb),
    ('skin_kemeja_jawara_sunda', 'cosmetic', 'Kemeja Pangsi Jawara Sunda', 'epic', 2, 950, 28, 0, 0, 0, 100, '{"slot":"skin","skin_id":"kemeja_jawara_sunda"}'::jsonb),
    ('hat_bucket_empang', 'cosmetic', 'Topi Bucket Anti-Panas Empang', 'uncommon', 1, 320, 8, 0, 0, 0, 100, '{"slot":"hat","hat_id":"bucket_empang"}'::jsonb),
    ('hat_kacamata_pro', 'cosmetic', 'Topi & Kacamata Polarized Pro', 'rare', 1, 480, 14, 0, 0, 0, 100, '{"slot":"hat","hat_id":"kacamata_pro"}'::jsonb),
    ('hat_peci_jawara', 'cosmetic', 'Peci Hitam Jawara Betawi', 'epic', 2, 550, 16, 0, 0, 0, 100, '{"slot":"hat","hat_id":"peci_jawara"}'::jsonb),
    ('cosmetic_starlight_cyan', 'cosmetic', 'Starlight Pelampung Neon Cyan', 'rare', 1, 420, 12, 0, 0, 0, 100, '{"slot":"starlight","starlight_id":"starlight_cyan"}'::jsonb),
    ('cosmetic_starlight_gold', 'cosmetic', 'Starlight Pelampung Emas Juara', 'epic', 2, 900, 25, 0, 0, 0, 100, '{"slot":"starlight","starlight_id":"starlight_gold"}'::jsonb)
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    rarity = EXCLUDED.rarity,
    min_level = EXCLUDED.min_level,
    gold_price = EXCLUDED.gold_price,
    diamond_price = EXCLUDED.diamond_price,
    stats_json = EXCLUDED.stats_json;

COMMIT;
