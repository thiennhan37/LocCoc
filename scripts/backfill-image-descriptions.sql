-- psql -v owner=UUID -v album=UUID -f scripts/backfill-image-descriptions.sql
-- Pass -v enqueue=1 to schedule the previewed album.
BEGIN;
CREATE TEMP TABLE pending_image_descriptions ON COMMIT DROP AS
SELECT p.id FROM moments p
WHERE p.owner_id=:'owner'::uuid AND p.album_id=:'album'::uuid
  AND p.state='active' AND p.deleted_at IS NULL AND p.media_type=0
  AND p.media_key=('/posts/media/' || p.id::text)
  AND NOT EXISTS (SELECT 1 FROM moment_image_descriptions d
      WHERE d.asset_id=coalesce(p.asset_id,p.id) AND d.config_version='v1')
  AND NOT EXISTS (SELECT 1 FROM post_media_jobs j WHERE j.post_id=p.id AND j.operation='describe_image_v1' AND NOT j.done);
SELECT count(*) AS eligible FROM pending_image_descriptions;
\if :{?enqueue}
\if :enqueue
INSERT INTO post_media_jobs(id,post_id,operation,attempts,available_at,done)
SELECT gen_random_uuid(),id,'describe_image_v1',0,CURRENT_TIMESTAMP,false FROM pending_image_descriptions
ON CONFLICT(post_id,operation) DO UPDATE SET attempts=0,available_at=CURRENT_TIMESTAMP,done=false,
lease=NULL,lease_until=NULL WHERE post_media_jobs.done;
\endif
\endif
COMMIT;
