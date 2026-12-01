# Post Video Publishing (7-Second Hold-to-Record)

## Context & Goal
Extend the existing photo-only social moment flow (`post-service`, both API Gateways, and `MobileApp`) so users can record and publish short videos (`mediaType = 1`) by holding down the camera shutter button, strictly capped at **7 seconds** on both mobile and backend.

## API & Storage Contract

### `POST /posts/videos`
- Requires `Authorization: Bearer <JWT>`. Forged identity headers are ignored by gateways and `post-service`.
- JSON request body (`VideoPostRequest`, bounded at `22 MiB` raw HTTP body before JSON parsing):
  - `requestId` (`UUID`, required): client-generated idempotency key and post ID.
  - `ownerId` (`UUID`, required): must match IAM-resolved authenticated owner (`403` on mismatch).
  - `videoBase64` (`String`, required): Base64-encoded MP4 or QuickTime (`ISO-BMFF` / `MOV`) payload, up to `15 MiB` decoded (`20,971,520` Base64 chars).
  - `caption` (`String`, optional, `<= 200` chars).
- **Server-side container & duration validation (`VideoDecoder`)**:
  - Parses ISO Base Media File Format / QuickTime atoms (`ftyp`, `moov`, `mvhd`, `trak`, `tkhd`, `mdia`, `mdhd`, `hdlr`, `mdat`) in pure Java without external native binaries.
  - Accepts only canonical MP4 (`video/mp4`) and QuickTime (`video/quicktime`) brands containing a valid `vide` track and non-empty `mdat` payload.
  - Extracts visual `width` and `height` (`1..4096`, accounting for 90°/270° `tkhd` rotation matrix).
  - Enforces duration `> 0 ms` and `<= 7,000 ms` (allowing up to `250 ms` hardware muxer/AAC frame-flush tolerance at the 7-second boundary, rejecting any longer clip with `400 INVALID_PARAMETER`).
- **Idempotency & S3 Durability**:
  - Uses the same two-phase durable intent (`draft` + `uploadHash` SHA-256 -> conditional `PutObject` with `If-None-Match: "*"` -> `activate`) as `POST /posts/photos`.
  - S3 object key: `posts/{id}.mp4` (or `.mov` for QuickTime, with content-type metadata stored in S3 and inferred on read).
  - Sets `mediaType = 1`, `mediaKey = "/posts/media/" + id`, `durationMs`, `width`, `height`, and `indexStatus = "ready"` (skipping image-only vector indexing while preserving `object_cleanup` on post/account deletion).

### `GET /posts/media/{id}`
- Enforces live `FeedAudienceClient` friend/owner/block authorization both before and after storage I/O (`Cache-Control: no-store`, `X-Content-Type-Options: nosniff`).
- For `mediaType = 0` (photo): unchanged (`image/png`, or `image/jpeg` when `preview=true`).
- For `mediaType = 1` (video):
  - `preview=false` (default): returns raw video bytes with `video/mp4` or `video/quicktime`.
  - `preview=true`: returns a generated `image/jpeg` video preview card so image-only surfaces (chat post references, memories calendar) remain compatible.

## Gateway Limits (`api-gateway` & `api-gateway-spring`)
- `POST /posts/videos`: request body limit `22 MiB`, upstream timeout `60s`.
- `GET /posts/media/{id}`: upstream response limit `16 MiB` and timeout `60s`.
- All other routes retain their existing `8 MiB` JSON limit and `10s–15s` timeouts.

## Mobile Capture, Preview & Feed Playback (`MobileApp`)
1. **Permissions & Audio Fallback**:
   - Declare `android.permission.RECORD_AUDIO` (Android) and `NSMicrophoneUsageDescription` (iOS).
   - `CameraSession` opens `CameraController` with `enableAudio: true`; if microphone permission is denied (`AudioAccess*`), it automatically retries with `enableAudio: false` so video recording still works silently.
2. **Hold-to-Record & 7-Second Auto-Stop (`CaptureMomentScreen`)**:
   - Short tap on `capture-moment`: captures photo (`PhotoEditorScreen`), unchanged.
   - Long-press hold on `capture-moment`: starts video recording, displays live countdown badge (`0.0s / 7.0s`) and circular progress ring around the shutter button.
   - Releasing finger before 7s stops recording immediately; holding to **7 seconds** triggers automatic stop even while the finger remains pressed, then navigates to `VideoEditorScreen`.
3. **Video Editor & Feed Playback**:
   - `VideoEditorScreen`: loops recorded video preview, allows mute/unmute toggle, caption (`<= 200` chars), retake, and idempotent publish via `PostApi.publishVideo`.
   - `FeedSliver` (`_FeedCard`): renders `mediaType == 1` posts with an auto-looping video player while the card is active in the viewport, pausing automatically when swiped away or backgrounded, and participating in `ViewDwell` seen tracking.
