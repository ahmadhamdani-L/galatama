CREATE TABLE IF NOT EXISTS privacy_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kind VARCHAR(12) NOT NULL CHECK (kind IN ('delete', 'privacy')),
    contact VARCHAR(254) NOT NULL,
    player_ref VARCHAR(128) NOT NULL,
    message VARCHAR(600) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS privacy_requests_queue ON privacy_requests(created_at);
