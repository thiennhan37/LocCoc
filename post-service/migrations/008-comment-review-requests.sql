BEGIN;
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS review_requested boolean NOT NULL DEFAULT false;

CREATE TABLE IF NOT EXISTS comment_review_requests (
    id uuid PRIMARY KEY,
    comment_id uuid NOT NULL REFERENCES post_comments(id) ON DELETE CASCADE,
    content_version integer NOT NULL,
    body text NOT NULL,
    prediction text,
    moderation_policy varchar(24) NOT NULL,
    requested_at timestamptz NOT NULL,
    UNIQUE (comment_id, content_version)
);
CREATE INDEX IF NOT EXISTS idx_comment_review_requests_queue ON comment_review_requests(requested_at, id);
COMMIT;
