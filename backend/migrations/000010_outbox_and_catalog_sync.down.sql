-- Rollback Migration 0010: Durable Payout Outbox & Catalog Sync

BEGIN;

DROP INDEX IF EXISTS idx_tournament_payout_outbox_pending;
DROP TABLE IF EXISTS tournament_payout_outbox;

UPDATE equipment
SET is_active = TRUE
WHERE id IN ('hat_caping_sunda', 'hat_bucket_empang', 'hat_kacamata_pro', 'hat_peci_jawara');

COMMIT;
