# Post S3 storage and JWT contract

See [ADR-016](../adr/ADR-016-post-s3-storage.md) and the [current Post deployment guide](unified-post-moments.md).

- POST /posts/photos requires Authorization: Bearer JWT. Request shape remains requestId, ownerId, imageBase64, caption. Server compares ownerId with IAM-verified UUID and stores the verified UUID. Forged identity headers are ignored.
- Missing/rejected token: 401; owner mismatch or blocked account: 403; unavailable IAM/storage: 503; object/request conflict: 409. Input validation and 8 MiB body limit remain in effect.
- PNG limit is 5 MiB, with dimensions up to 2048. Keys follow `posts/{uuid}.png`. Post commits the upload intent before the conditional S3 write. An identical retry can reconcile an object already written to S3.
- `GET /posts/media/{uuid}` checks the current audience, post state and deletion. The default response is PNG. `preview=true` returns a JPEG preview. The bucket is private.
- POST_S3_ENDPOINT/REGION/BUCKET/PATH_STYLE/ACCESS_KEY/SECRET_KEY configure storage. MEDIA_S3 credentials are a local fallback; absent credentials use AWS default chain. Credential pairs must be complete. HTTP endpoints are for loopback/local development; use HTTPS for remote deployments.
- POST_LEGACY_READ_ENABLED defaults false. POST_MEDIA_DIR is read-only and consulted only for NoSuchKey. NoSuchBucket/AccessDenied/network errors fail closed.
- Migration CLI defaults dry-run, supports --apply and --create-bucket. It refuses public bucket policies/ACLs, verifies SHA-256, reports per-file results, preserves original files and rejects conflicting destination bytes.
- Mobile Home passes UserApiClient to capture/editor and PostApi. Upload cannot use anonymous transport; token refresh retries the same request once. Account invalidation is handled by the session coordinator.

Validation commands and setup are documented in post-service/README.md.
