BEGIN;
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS display_level varchar(16);
UPDATE post_comments SET display_level = 'CLEAN' WHERE moderation_status = 'APPROVED' AND display_level IS NULL;

ALTER TABLE comment_reviews ADD COLUMN IF NOT EXISTS display_level varchar(16);
UPDATE comment_reviews SET display_level = 'CLEAN' WHERE decision = 'APPROVED' AND display_level IS NULL;
COMMIT;
