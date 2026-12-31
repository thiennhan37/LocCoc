# ADR-030 · Bình luận bài viết

Trạng thái: Đã chốt phạm vi phiên bản đầu.

`post-service` sở hữu bình luận và lưu trong PostgreSQL cùng bài viết. Gateway chuyển tiếp theo tiền tố `/posts` hiện có. Flutter mở danh sách bình luận từ thẻ bài viết.

Bài viết xã hội áp dụng quyền chủ bài và bạn bè theo `PostAccess`. Mỗi thao tác kiểm tra phiên đăng nhập và quyền truy cập hiện tại. Bình luận có tối đa một cấp trả lời. Tác giả được sửa và xóa, chủ bài được ẩn.

Danh sách dùng phân trang theo thời điểm và ID. Các thao tác ghi dùng khóa bài viết trong giao dịch để phối hợp với thao tác xóa bài. [ADR-031](ADR-031-comment-moderation.md) bổ sung chính sách kiểm duyệt tự động `auto-v1` và trạng thái `UNKNOWN`.

Post tính tổng bình luận đã duyệt ở mức `CLEAN` và `OFFENSIVE` trực tiếp từ dữ liệu kiểm duyệt hiện tại. Tổng gồm cả trả lời trong các chuỗi đủ điều kiện và được trả cùng bảng tin và danh sách bình luận.

Xem [đặc tả bình luận](../specs/post-comments.md) để biết hợp đồng và cách kiểm thử.
