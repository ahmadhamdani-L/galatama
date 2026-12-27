BEGIN;

DROP INDEX IF EXISTS idx_player_profiles_global_rank;
DROP TABLE IF EXISTS player_ad_ticket_progress;
DROP TABLE IF EXISTS player_daily_retention;

COMMIT;
