DROP TABLE IF EXISTS ad_catch_claims;
ALTER TABLE player_ad_ticket_progress
    DROP COLUMN IF EXISTS double_catch, DROP COLUMN IF EXISTS free_repair,
    DROP COLUMN IF EXISTS double_daily, DROP COLUMN IF EXISTS emergency_bait;
