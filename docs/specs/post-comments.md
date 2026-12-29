# Bình luận bài viết

## Phạm vi

- Chủ bài và bạn bè có phiên đăng nhập hợp lệ được xem, viết và trả lời bình luận trên bài xã hội còn hoạt động. Quyền truy cập bộ sưu tập riêng tư tiếp tục theo luồng Moments.
- Bình luận và trả lời hỗ trợ văn bản và emoji, tối đa 1.000 ký tự Unicode sau khi bỏ khoảng trắng đầu và cuối. Mỗi bình luận gốc có một cấp trả lời.
- Tác giả được sửa và xóa nội dung của mình. Chủ bài được ẩn bình luận của người khác. Khi bình luận gốc bị ẩn hoặc xóa, toàn bộ chuỗi trả lời biến mất khỏi giao diện.
- Tên người viết lấy từ hồ sơ tại thời điểm đăng. Toàn bộ luồng bình luận kế thừa phạm vi người xem của bài.
- Khi tài khoản bị xóa, Post xóa nội dung và tên hiển thị đã lưu của các bình luận thuộc tài khoản đó.
- Bình luận mới hoặc sửa bắt đầu ở `UNKNOWN`. Chính sách `auto-v1` chuyển kết quả đủ ngưỡng sang `APPROVED` và gán `displayLevel` để lọc theo chế độ xem. Nếu vẫn ở `UNKNOWN`, tác giả thấy thông báo “Bình luận chưa được hiển thị” khi còn truy cập được chuỗi. Xem [đặc tả kiểm duyệt tự động](comment-moderation-v3.md).

## API

Tất cả đường dẫn dưới đây bắt đầu bằng `/posts/{postId}/comments`, dùng Bearer session và trả dữ liệu với `Cache-Control: no-store`.

| Phương thức | Đường dẫn tương đối | Hợp đồng |
| --- | --- | --- |
| GET | Đường dẫn gốc | `parentId` trống để lấy bình luận gốc hoặc là ID gốc để lấy trả lời. `limit` mặc định 20, tối đa 50. `cursor` lấy từ phản hồi trước trong cùng chế độ xem. `view` nhận `DEFAULT`, `EXPANDED` hoặc `ALL`. Chỉ chủ bài được dùng `ALL`. |
| POST | Đường dẫn gốc | `{requestId, body, parentId?}`. Với trả lời, gửi kèm tham số `view` nếu đang dùng chế độ mở rộng. Gửi lại cùng request ID của người viết trên cùng bài dùng lại bản ghi. |
| PATCH | `/{commentId}` | `{body}`. Tác giả sửa nội dung. Với trả lời, gửi kèm tham số `view` của chuỗi. |
| DELETE | `/{commentId}` | Tác giả xóa bình luận. |
| PUT | `/{commentId}/hidden` | Chủ bài ẩn bình luận của người khác. |

Danh sách trả `{items, nextCursor, canViewAll}`. Kết quả chứa `moderationStatus`, `contentVersion`, `displayLevel`, ID, tên người viết, nội dung, thời điểm tạo và sửa, số trả lời và quyền thao tác của người xem. Gốc mới nhất đứng trước, trả lời cũ nhất đứng trước. Bài hoặc bình luận nằm ngoài phạm vi truy cập trả 404.

`GET /posts/feed` trả thêm `canComment` trên mỗi bài để Flutter chỉ hiện nút bình luận cho bài xã hội.

## Lưu trữ và triển khai

Thêm bảng `post_comments` trong cơ sở dữ liệu Post, khóa ngoại tới bài viết và bình luận cha, chỉ mục cho phân trang và ràng buộc duy nhất cho request ID theo bài và người viết. Flutter tải danh sách khi mở bình luận và chỉ tải trả lời khi người dùng mở một chuỗi.

Áp dụng `post-service/migrations/004-post-comments.sql` rồi `post-service/migrations/005-comment-moderation.sql`, `post-service/migrations/006-comment-display-level.sql` và `post-service/migrations/007-auto-comment-moderation.sql` vào PostgreSQL của Post trước khi chạy với `POST_DB_DDL_AUTO=validate`.

Kiểm thử quyền truy cập, bình luận của chủ bài, trả lời một cấp, giới hạn nội dung, phân trang, gửi lại, và quyền sửa, xóa hoặc ẩn.
