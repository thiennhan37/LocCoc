# API bài viết và kỷ niệm

`post-service` chạy mặc định ở cổng 8089. Hai Gateway chuyển tiếp `/posts` và `/moments` qua `POST_SERVICE_URL`. Ứng dụng gửi Bearer token qua Gateway. Post xác minh tài khoản và quyền truy cập hiện tại. [Hướng dẫn triển khai](unified-post-moments.md)

| API | Hành vi |
| --- | --- |
| `POST /posts/photos` | Đăng ảnh xã hội với quyền `FRIENDS`. Gửi `requestId`, `ownerId`, `imageBase64` và `caption` tùy chọn. Có thể gửi lại cùng nội dung và `requestId` khi mất phản hồi. |
| `GET /posts/feed` | Lấy bài còn khả dụng cho người xem, phân trang theo cursor. Có thể lọc theo `ownerId`. |
| `GET /posts/media/{id}` | Đọc ảnh khi còn quyền xem bài. Mặc định trả PNG. `preview=true` trả JPEG xem trước. |
| `DELETE /posts/{id}` | Chủ bài xóa bài. Post đánh dấu metadata đã xóa và đưa việc dọn ảnh, chỉ mục vào hàng đợi. |
| `/posts/{postId}/comments` | Đọc, tạo và quản lý bình luận trên bài xã hội. [Hợp đồng bình luận](post-comments.md) |
| `/posts/{id}/reaction`, `/posts/{id}/reactions` và `/posts/{id}/seen` | Quản lý cảm xúc và ghi nhận lượt xem. [Tương tác bài viết](post-interactions.md) |
| `POST /posts/photos/enhance` | Tạo bản xem trước chỉnh ảnh trước khi đăng. [Hợp đồng xem trước](post-ai-preview.md) |
| `/moments` | Tạo, tải ảnh, duyệt, tìm kiếm và xóa kỷ niệm riêng tư. [Hướng dẫn Post và Moments](unified-post-moments.md) |

`POST /posts` vẫn phục vụ client gửi metadata của media đã có. API yêu cầu Bearer token, xác minh `ownerId` theo phiên và trả `201 Created`. Luồng đăng ảnh Flutter dùng `POST /posts/photos`. [Trình sửa ảnh](photo-editor-local.md) · [Lưu trữ S3](post-s3-storage.md)
