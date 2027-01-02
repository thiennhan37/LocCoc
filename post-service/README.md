# Java Post + private Moments

Search keeps the original query for accent-insensitive, typo-tolerant caption,
tag and place matching. Python normalizes only visual queries into English;
translation failures retain metadata-only search. See
[query routing](../docs/specs/moments/english-query-fuzzy-caption.md).

`post-service` is the sole owner of social posts, private gallery/search, S3 images and durable indexing/erasure jobs. Port **8089**. Both gateways forward `/posts` and `/moments` here; the Nest Moments runtime has been retired.

Start with the [Post API](../docs/specs/post-service.md), the [deployment, migration and verification guide](../docs/specs/unified-post-moments.md), and [ADR-019](../docs/adr/ADR-019-unified-post-moments.md).

Post create, delete, media, feed, reaction, comment, gallery and search APIs require a live Bearer session. Social photo publication uses FRIENDS. Gallery uploads and imports use PRIVATE. Post checks `ownerId` in legacy requests against IAM. Deletion tombstones metadata and schedules S3 and vector erasure.

`POST /posts/photos` retains the stable `requestId` + base64 PNG contract. Database locking and committed upload intent make identical retries safe across service instances. `/moments` preserves the existing gallery API with JPEG/PNG/WebP upload (10 MiB input), normalized PNG display and JPEG embedding. AI disabled/unavailable gives metadata-only search unless semantic results are explicitly required.

See [the environment template](.env.example) for configuration. Apply the [base schema](schema-postgresql.sql) and the [Post migrations](../docs/specs/unified-post-moments.md#running-the-unified-services) for the target database before starting with `POST_DB_DDL_AUTO=validate`.

Run `pnpm start:post` from the repository root with JDK 21 for local development. On Windows, point `JAVA_HOME` at a JDK 21 installation; if PostgreSQL rejects the client timezone as `Asia/Saigon`, set `JAVA_TOOL_OPTIONS=-Duser.timezone=UTC` in that terminal. The launcher fills missing semantic flag/service token/actor secret from the existing Python `.env`, without copying Gemini keys or changing files. Explicit Post settings still win. Direct Maven/IDE launches require those values in Post's own environment. An empty Qdrant index with unattempted pending jobs means visual search has not been enabled in Post.

Existing local PNG migration remains available via `node scripts/migrate-post-media.mjs` (dry run by default). Source legacy Moments data uses the separate `moment-import` profile documented in the guide. No migration runs automatically.

Postman: `postman/LocCoc IAM - API Gateway.postman_collection.json` remains the single collection.

## Feed pagination

`GET /posts/feed` sorts by capture time (falling back to creation time), newest first, independently of seen state. `ownerId` selects an authorized author and uses creation-time order with the `(owner_id, deleted_at, created_at DESC, id DESC)` index. Both paths enforce active state, current audience and visibility; private moments are visible only to their owner. Pages use bounded keyset cursors with a one-hour snapshot; author cursors are scoped to that owner.

## Comments

Comments use the existing `/posts` Gateway route. Apply [migration 004](migrations/004-post-comments.sql), [005](migrations/005-comment-moderation.sql), [006](migrations/006-comment-display-level.sql), [007](migrations/007-auto-comment-moderation.sql), and [008](migrations/008-comment-review-requests.sql) in order where pending. [Comment API and access rules](../docs/specs/post-comments.md)

With `POST_COMMENT_MANUAL_REVIEW_ENABLED=false`, new comments and edits use `auto-v4`. Manual review writes `manual-v1`. Existing comments retain the policy recorded for their current version.

Use the [verified LocCoc-HSD v1.2 epoch 2 checkpoint](../ai-service/README.md#kiểm-duyệt-bình-luận--loccoc-hsd-v12-epoch-2) with matching `AI_SERVICE_TOKEN` and `AI_ACTOR_SECRET` in both services. Set `POST_AI_SERVICE_URL` to the internal FastAPI origin. Post accepts only `loccoc-hsd-v1.2@visobert-v12-colab-10e-01-epoch-02` and checks the highest-scoring label against the three probabilities. The score must be at least `0.80` for CLEAN, `0.72` for OFFENSIVE, or `0.78` for HATE. Truncation takes priority over confidence.

While waiting, Post stores `UNKNOWN / AI_PENDING`. OFFENSIVE and untruncated low-confidence comments with `P(HATE) < 0.10` require confirmation before publication. Other low-confidence and HATE comments stay private to the author while they edit or request a review. Technical errors allow retry. For the two live tests, start FastAPI and export the same settings plus `TEST_LIVE_MODERATION=true` in the test shell.

```powershell
.\mvnw.cmd test '-Dtest=PostCommentApiTests,PostCommentAutomaticModerationTests,CommentReviewerAccessTests,CommentModerationPolicyTests'
```

## AI preview before publishing (2026-11-17)

- Mobile composer: **Sửa ảnh bằng AI** -> select diary/sticker -> explicitly generate
  -> compare by holding -> **Dùng ảnh này** -> publish normally. Restore original
  remains available. Every explicit generation shows the stated 2,000 VND API cost.
- Authenticated `POST /posts/photos/enhance` takes requestId (UUID), imageBase64
  (PNG <=5 MiB, <=2048 px), filterId. Returns imageBase64 and mimeType, no post/S3 write.
- `AI_SERVICE_URL` configures the internal AI origin (default http://127.0.0.1:8087).
  Gemini credentials/model stay in ai-service; no new provider API is required.
- Apply the additive `ai_preview_attempts` table/index from schema-postgresql.sql
  when Hibernate schema update is disabled. Attempts persist before the provider
  call. Duplicate IDs return 409, including failed/uncertain attempts; new explicit
  generation uses a new ID and can incur another fee. No automatic retry.
- Preview deadlines: provider client 65s, either Gateway 75s, mobile 90s. The normal
  publish path retains its existing behavior. Five attempts/user/minute per instance;
  multi-instance quota coordination is not included. Ledger contains no images.
- Test with mocks only. A successful mock proves protocol/flow, not real Gemini
  compatibility or visual quality. Canceling a preview cannot undo provider billing.
- Contract and decision: docs/specs/post-ai-preview.md, docs/adr/ADR-020-post-ai-preview.md.
