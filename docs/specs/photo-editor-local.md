# Photo editor and authenticated publishing

Flutter renders the composed image locally and uploads the PNG through the authenticated Post API. The server stores new images in its private S3 bucket. [Post API](post-service.md) · [S3 storage](post-s3-storage.md)

After capture, open a black full-screen editor inspired by the supplied screenshot: rounded square preview, 30 filters in five groups (Tự nhiên, Film, Cảm xúc, Đơn sắc, Sáng tạo) with live thumbnails and a strength slider, chibi heads and movable stickers (see below), editable text near bottom, cancel/retake and central send action. Everything fits on one page: the preview shrinks to the free height, tool panels keep a fixed height and notices overlay the photo, so the send button never moves. Export a 1080x1080 PNG with the same crop, filter and text. Preview controls are not burned into the image. Only real post publishing is shown; no fabricated friends/recipients.

Chibi and stickers run entirely on the phone and never call ai-service. ML Kit (google_mlkit_face_detection, bundled model) returns face position, tilt, smile and eye state; the app draws a vector chibi head with skin and hair colors sampled from the photo. When no face is found, one head is placed at the center for manual positioning. Stickers and chibi heads share the same drag, pinch and rotate layer and are burned into the exported PNG.

`POST /posts/photos` accepts a request UUID, owner UUID, base64 PNG and optional caption of up to 200 characters. Post verifies the owner against the Bearer session. The request UUID is also the post ID. Matching retries return the original result, and conflicting requests return 409. Post commits the upload intent before writing to S3. Post checks current access on media reads and schedules erasure when the post is deleted.

Mobile retains the editor after a failed publish and reuses the same bytes and request ID for a retry. Editing the photo or caption starts a new upload attempt. The composer blocks repeated sends while publishing.

The Post and Flutter test suites cover upload validation, request retries, image export and navigation. [Verification commands](unified-post-moments.md#verification-commands)
