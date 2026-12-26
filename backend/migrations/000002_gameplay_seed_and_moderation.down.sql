BEGIN;

DROP TABLE IF EXISTS chat_reports CASCADE;
ALTER TABLE player_profiles DROP COLUMN IF EXISTS equipped_bait_id;

COMMIT;
