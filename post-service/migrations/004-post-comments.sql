CREATE TABLE IF NOT EXISTS post_comments (
    id UUID PRIMARY KEY,
    post_id UUID NOT NULL REFERENCES moments(id) ON DELETE CASCADE,
    parent_id UUID REFERENCES post_comments(id) ON DELETE CASCADE,
    author_id UUID NOT NULL,
    request_id UUID NOT NULL,
    author_name VARCHAR(256) NOT NULL,
    body TEXT,
    created_at TIMESTAMPTZ NOT NULL,
    edited_at TIMESTAMPTZ,
    hidden_at TIMESTAMPTZ,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_post_comments_request UNIQUE (post_id, author_id, request_id)
);
CREATE INDEX IF NOT EXISTS idx_post_comments_thread ON post_comments (post_id, parent_id, created_at, id);
CREATE INDEX IF NOT EXISTS idx_post_comments_author ON post_comments (author_id);
