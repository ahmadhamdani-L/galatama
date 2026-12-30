-- Migration 000012: Bait Gift/Barter Trades & Real-Time 5v5 Clan War Matches
CREATE TABLE IF NOT EXISTS bait_trades (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    from_user_id      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    to_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    trade_type        VARCHAR(16) NOT NULL CHECK (trade_type IN ('gift', 'barter')),
    offer_item_type   VARCHAR(24) NOT NULL CHECK (offer_item_type IN ('bait_ingredient', 'prepared_bait')),
    offer_item_id     VARCHAR(64) NOT NULL,
    offer_qty         INT NOT NULL CHECK (offer_qty > 0 AND offer_qty <= 50),
    request_item_type VARCHAR(24) NOT NULL DEFAULT '',
    request_item_id   VARCHAR(64) NOT NULL DEFAULT '',
    request_qty       INT NOT NULL DEFAULT 0 CHECK (request_qty >= 0 AND request_qty <= 50),
    status            VARCHAR(16) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'completed', 'declined', 'cancelled')),
    note              VARCHAR(120) NOT NULL DEFAULT '',
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    resolved_at       TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_bait_trades_to_user ON bait_trades (to_user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_bait_trades_from_user ON bait_trades (from_user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS clan_war_matches (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    room_id         VARCHAR(64) NOT NULL,
    pond_id         VARCHAR(48) NOT NULL,
    clan_a_tag      VARCHAR(16) NOT NULL,
    clan_b_tag      VARCHAR(16) NOT NULL,
    clan_a_score_kg NUMERIC(10,3) NOT NULL DEFAULT 0,
    clan_b_score_kg NUMERIC(10,3) NOT NULL DEFAULT 0,
    winner_tag      VARCHAR(16) NOT NULL DEFAULT '',
    status          VARCHAR(16) NOT NULL DEFAULT 'active',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ended_at        TIMESTAMPTZ
);
