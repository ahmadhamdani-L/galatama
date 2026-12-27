-- ============================================================================
-- GALATAMA INDONESIA ONLINE - MIGRATION 0007
-- Persistent 7-Day Check-In / Daily Quests, Persistent Ad Ticket Caps,
-- & Global Leaderboard / Season Rank Index
-- ============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS player_daily_retention (
    user_id            UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    last_checkin_date  VARCHAR(16) NOT NULL DEFAULT '',
    streak_day         INT NOT NULL DEFAULT 0 CHECK (streak_day >= 0 AND streak_day <= 7),
    quest_date         VARCHAR(16) NOT NULL DEFAULT '',
    catch_count        INT NOT NULL DEFAULT 0 CHECK (catch_count >= 0),
    craft_count        INT NOT NULL DEFAULT 0 CHECK (craft_count >= 0),
    heavy_catch_count  INT NOT NULL DEFAULT 0 CHECK (heavy_catch_count >= 0),
    claimed_quests     JSONB NOT NULL DEFAULT '{}'::jsonb,
    updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS player_ad_ticket_progress (
    user_id               UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    utc_date              VARCHAR(16) NOT NULL DEFAULT '',
    watched_toward_next   INT NOT NULL DEFAULT 0 CHECK (watched_toward_next >= 0),
    tickets_earned_today  INT NOT NULL DEFAULT 0 CHECK (tickets_earned_today >= 0),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_player_profiles_global_rank
    ON player_profiles (heaviest_catch_kg DESC, total_catches DESC, xp DESC);

COMMIT;
