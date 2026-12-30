DROP INDEX IF EXISTS idx_chat_reports_queue;
ALTER TABLE chat_reports DROP COLUMN IF EXISTS status;
