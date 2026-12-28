-- ============================================================================
-- GALATAMA INDONESIA ONLINE - MIGRATION 0010
-- Release Audit Hardening:
--   B17: Deactivate unrendered paid hat cosmetics from active shop catalog
--   B13: Durable tournament_payout_outbox table for crash-safe prize delivery
-- ============================================================================

BEGIN;

-- 1. Deactivate unrendered paid hat items so the shop never advertises items without 3D meshes
UPDATE equipment
SET is_active = FALSE
WHERE id IN ('hat_caping_sunda', 'hat_bucket_empang', 'hat_kacamata_pro', 'hat_peci_jawara');

-- 2. Durable outbox for tournament prize payouts (survives process crashes & DB outages)
CREATE TABLE IF NOT EXISTS tournament_payout_outbox (
    idempotency_key VARCHAR(128) PRIMARY KEY,
    tournament_id   VARCHAR(64) NOT NULL,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    currency_type   VARCHAR(16) NOT NULL CHECK (currency_type IN ('gold', 'diamond', 'ticket')),
    delta           BIGINT NOT NULL CHECK (delta > 0),
    status          VARCHAR(16) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'delivered')),
    attempts        INT NOT NULL DEFAULT 0,
    last_error      TEXT NOT NULL DEFAULT '',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    delivered_at    TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_tournament_payout_outbox_pending
    ON tournament_payout_outbox(status, created_at)
    WHERE status = 'pending';

COMMIT;
