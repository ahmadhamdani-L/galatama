ALTER TABLE chat_reports ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'open'
    CHECK (status IN ('open', 'resolved', 'dismissed', 'banned'));
CREATE INDEX IF NOT EXISTS idx_chat_reports_queue ON chat_reports ((status = 'open') DESC, created_at DESC);
