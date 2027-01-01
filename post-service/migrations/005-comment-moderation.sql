BEGIN;
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS moderation_status varchar(24) NOT NULL DEFAULT 'APPROVED';
ALTER TABLE post_comments ALTER COLUMN moderation_status SET DEFAULT 'PENDING_REVIEW';
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS moderation_policy varchar(24) NOT NULL DEFAULT 'legacy';
ALTER TABLE post_comments ALTER COLUMN moderation_policy SET DEFAULT 'manual-v1';
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS content_version integer NOT NULL DEFAULT 1;
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS prediction text;
CREATE INDEX IF NOT EXISTS idx_comment_review_queue ON post_comments(created_at, id)
  WHERE moderation_status='PENDING_REVIEW' AND hidden_at IS NULL AND deleted_at IS NULL;
CREATE TABLE IF NOT EXISTS comment_reviews (
  id uuid PRIMARY KEY, comment_id uuid NOT NULL REFERENCES post_comments(id) ON DELETE CASCADE,
  content_version integer NOT NULL, reviewer_id uuid NOT NULL, decision varchar(24) NOT NULL,
  reviewed_at timestamptz NOT NULL, UNIQUE(comment_id, content_version)
);
COMMIT;
