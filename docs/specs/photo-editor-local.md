# Photo editor and authenticated publishing

Flutter renders the composed image locally and uploads the PNG through the authenticated Post API. The server stores new images in its private S3 bucket. [Post API](post-service.md) · [S3 storage](post-s3-storage.md)

After capture, open a black full-screen editor inspired by the supplied screenshot: rounded square preview, five filters (Gốc, Đen trắng, Ấm, Lạnh, Vintage), editable text near bottom, cancel/retake and central send action. Export a 1080x1080 PNG with the same crop, filter and text. Preview controls are not burned into the image. Only real post publishing is shown; no fabricated friends/recipients.

`POST /posts/photos` accepts a request UUID, owner UUID, base64 PNG and optional caption of up to 200 characters. Post verifies the owner against the Bearer session. The request UUID is also the post ID. Matching retries return the original result, and conflicting requests return 409. Post commits the upload intent before writing to S3. Post checks current access on media reads and schedules erasure when the post is deleted.

Mobile retains the editor after a failed publish and reuses the same bytes and request ID for a retry. Editing the photo or caption starts a new upload attempt. The composer blocks repeated sends while publishing.

The Post and Flutter test suites cover upload validation, request retries, image export and navigation. [Verification commands](unified-post-moments.md#verification-commands)
