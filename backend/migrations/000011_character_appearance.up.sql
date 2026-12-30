-- Migration 000011: Persistent Character Studio customization (gender, 3D hairstyle, hair color, skin tone, cap toggle)
ALTER TABLE player_profiles
    ADD COLUMN IF NOT EXISTS gender VARCHAR(16) NOT NULL DEFAULT 'male',
    ADD COLUMN IF NOT EXISTS hairstyle VARCHAR(32) NOT NULL DEFAULT 'short',
    ADD COLUMN IF NOT EXISTS hair_color VARCHAR(32) NOT NULL DEFAULT 'jet_black',
    ADD COLUMN IF NOT EXISTS skin_tone VARCHAR(32) NOT NULL DEFAULT 'sawo_matang',
    ADD COLUMN IF NOT EXISTS wear_cap BOOLEAN NOT NULL DEFAULT TRUE;
