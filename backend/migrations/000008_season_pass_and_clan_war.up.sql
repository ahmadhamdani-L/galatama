-- ============================================================================
-- GALATAMA INDONESIA ONLINE - MIGRATION 0008
-- Persistent 10-Tier Season Pass Claims & Clan War Aggregated Leaderboard Index
-- ============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS player_season_pass_claims (
    user_id      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    season_id    VARCHAR(32) NOT NULL DEFAULT 'season_1_nusantara',
    tier         INT NOT NULL CHECK (tier >= 1 AND tier <= 10),
    track        VARCHAR(16) NOT NULL DEFAULT 'free' CHECK (track IN ('free', 'vip')),
    claimed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, season_id, tier, track)
);

CREATE INDEX IF NOT EXISTS idx_clans_war_points
    ON clans (total_clan_points DESC, member_count DESC, id ASC);

COMMIT;
