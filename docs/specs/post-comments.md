# Bình luận bài viết

## Phạm vi

- Chủ bài và bạn bè có phiên đăng nhập hợp lệ được xem, viết và trả lời bình luận trên bài xã hội còn hoạt động. Quyền truy cập bộ sưu tập riêng tư tiếp tục theo luồng Moments.
- Bình luận và trả lời hỗ trợ văn bản và emoji, tối đa 1.000 ký tự Unicode sau khi bỏ khoảng trắng đầu và cuối. Mỗi bình luận gốc có một cấp trả lời.
- Tác giả được sửa và xóa nội dung của mình. Chủ bài được ẩn bình luận của người khác. Khi bình luận gốc bị ẩn hoặc xóa, toàn bộ chuỗi trả lời biến mất khỏi giao diện.
- Tên người viết lấy từ hồ sơ tại thời điểm đăng. Toàn bộ luồng bình luận kế thừa phạm vi người xem của bài.
- Khi tài khoản bị xóa, Post xóa nội dung và tên hiển thị đã lưu của các bình luận thuộc tài khoản đó.
- Bình luận mới hoặc sửa bắt đầu ở `UNKNOWN`. Chính sách `auto-v4` có thể đăng ngay, yêu cầu xác nhận hoặc giữ bình luận cho tác giả chỉnh sửa và yêu cầu xem xét. Xem [đặc tả kiểm duyệt tự động](comment-moderation-v3.md).

## API

### Xác nhận gửi và yêu cầu xem xét

Chính sách `auto-v4` giữ ngưỡng phân lớp của `auto-v3`. CLEAN được đăng ngay. OFFENSIVE và kết quả dưới ngưỡng có `P(HATE) < 0.10` cần tác giả xác nhận rồi mới hiển thị ở chế độ mở rộng hoặc Xem tất cả. HATE và kết quả dưới ngưỡng còn lại chỉ tác giả thấy. Nội dung bị cắt cần chỉnh sửa. Lỗi kiểm tra cho phép thử lại.

`PUT /{commentId}/moderation?view=...` nhận `{contentVersion, action}`. `CONFIRM` đăng đúng phiên bản được phép. `REQUEST_REVIEW` lưu một yêu cầu cho phiên bản được cảnh báo hoặc bị giữ do phân loại. `RETRY` kiểm tra lại sau lỗi kỹ thuật. Kết quả trả bình luận cập nhật cùng `moderationAction` và `reviewRequested` dành cho tác giả. Phiên bản cũ trả 409. Nội dung chưa đăng bị loại khỏi mọi chế độ đọc của người khác và khỏi tổng số bình luận.

Trang duyệt hiện có nhận thêm yêu cầu của tác giả. Nút Yêu cầu xem xét lại gửi nội dung và dự đoán tại thời điểm đó. Khi tác giả sửa câu, admin vẫn có thể gán nhãn cho bản cũ và bản mới giữ quyết định riêng. Khi admin chấp thuận một bản chưa đăng, tác giả có thể chọn đăng ở phạm vi được duyệt. Xóa bình luận hoặc tài khoản sẽ xóa nội dung các bản đã gửi xem xét.

Tất cả đường dẫn dưới đây bắt đầu bằng `/posts/{postId}/comments`, dùng Bearer session và trả dữ liệu với `Cache-Control: no-store`.

| Phương thức | Đường dẫn tương đối | Hợp đồng |
| --- | --- | --- |
| GET | Đường dẫn gốc | `parentId` trống để lấy bình luận gốc hoặc là ID gốc để lấy trả lời. `limit` mặc định 20, tối đa 50. `cursor` lấy từ phản hồi trước trong cùng chế độ xem. `view` nhận `DEFAULT`, `EXPANDED` hoặc `ALL`. Chỉ chủ bài được dùng `ALL`. |
| POST | Đường dẫn gốc | `{requestId, body, parentId?}`. Với trả lời, gửi kèm tham số `view` nếu đang dùng chế độ mở rộng. Gửi lại cùng request ID của người viết trên cùng bài dùng lại bản ghi. |
| PATCH | `/{commentId}` | `{body}`. Tác giả sửa nội dung. Với trả lời, gửi kèm tham số `view` của chuỗi. |
| DELETE | `/{commentId}` | Tác giả xóa bình luận. |
| PUT | `/{commentId}/hidden` | Chủ bài ẩn bình luận của người khác. |

Danh sách trả `{items, nextCursor, canViewAll, commentCount}`. Kết quả chứa `moderationStatus`, `contentVersion`, `displayLevel`, ID, tên người viết, nội dung, thời điểm tạo và sửa, số trả lời và quyền thao tác của người xem. Gốc mới nhất đứng trước, trả lời cũ nhất đứng trước. Bài hoặc bình luận nằm ngoài phạm vi truy cập trả 404.

`GET /posts/feed` trả `canComment` và `commentCount` trên mỗi bài. Flutter hiện tổng trên nút bình luận của bài xã hội và cập nhật khi mở danh sách hoặc sau khi gửi, sửa, xóa hay ẩn bình luận. Bài riêng tư trả tổng bằng 0.

`commentCount` là tổng số bình luận gốc và trả lời đã `APPROVED`, có mức `CLEAN` hoặc `OFFENSIVE` và chưa bị ẩn hoặc xóa. Một trả lời chỉ được tính khi bình luận gốc cũng đủ điều kiện. Tổng áp dụng cho toàn bài, độc lập với phân trang và chế độ xem.

## Lưu trữ và triển khai

Thêm bảng `post_comments` trong cơ sở dữ liệu Post, khóa ngoại tới bài viết và bình luận cha, chỉ mục cho phân trang và ràng buộc duy nhất cho request ID theo bài và người viết. Flutter tải danh sách khi mở bình luận và chỉ tải trả lời khi người dùng mở một chuỗi.

Áp dụng các migration bình luận từ `004-post-comments.sql` đến `008-comment-review-requests.sql` theo thứ tự vào PostgreSQL của Post trước khi chạy với `POST_DB_DDL_AUTO=validate`.

Kiểm thử quyền truy cập, bình luận của chủ bài, trả lời một cấp, giới hạn nội dung, phân trang, gửi lại, và quyền sửa, xóa hoặc ẩn.
