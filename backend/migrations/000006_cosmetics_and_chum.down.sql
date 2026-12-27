BEGIN;

DELETE FROM equipment WHERE id IN (
    'skin_jersey_merah_putih',
    'skin_hoodie_malam_neon',
    'skin_kemeja_jawara_sunda',
    'hat_bucket_empang',
    'hat_kacamata_pro',
    'hat_peci_jawara',
    'cosmetic_starlight_cyan',
    'cosmetic_starlight_gold'
);

ALTER TABLE player_profiles
    DROP COLUMN IF EXISTS starlight_cosmetic;

COMMIT;
