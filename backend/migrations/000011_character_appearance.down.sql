ALTER TABLE player_profiles
    DROP COLUMN IF EXISTS wear_cap,
    DROP COLUMN IF EXISTS skin_tone,
    DROP COLUMN IF EXISTS hair_color,
    DROP COLUMN IF EXISTS hairstyle,
    DROP COLUMN IF EXISTS gender;
