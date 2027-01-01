BEGIN;
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS moderation_reason varchar(32);
UPDATE post_comments
SET moderation_status = 'UNKNOWN', moderation_reason = 'LEGACY_PENDING'
WHERE moderation_status = 'PENDING_REVIEW';
ALTER TABLE post_comments ALTER COLUMN moderation_status SET DEFAULT 'UNKNOWN';
ALTER TABLE post_comments ALTER COLUMN moderation_policy SET DEFAULT 'auto-v1';
COMMIT;
