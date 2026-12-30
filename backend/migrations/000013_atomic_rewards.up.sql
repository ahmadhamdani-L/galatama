ALTER TABLE player_ad_ticket_progress
    ADD COLUMN IF NOT EXISTS double_catch INTEGER NOT NULL DEFAULT 0 CHECK (double_catch >= 0),
    ADD COLUMN IF NOT EXISTS free_repair INTEGER NOT NULL DEFAULT 0 CHECK (free_repair >= 0),
    ADD COLUMN IF NOT EXISTS double_daily INTEGER NOT NULL DEFAULT 0 CHECK (double_daily >= 0),
    ADD COLUMN IF NOT EXISTS emergency_bait INTEGER NOT NULL DEFAULT 0 CHECK (emergency_bait >= 0);

CREATE TABLE IF NOT EXISTS ad_catch_claims (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    catch_ref TEXT NOT NULL,
    PRIMARY KEY(user_id, catch_ref)
);
