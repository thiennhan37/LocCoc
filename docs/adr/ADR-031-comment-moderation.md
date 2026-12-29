# ADR-031 · Kiểm duyệt bình luận bằng ViSoBERT

Trạng thái đề xuất cho demo v3 trên nhánh `feature/comment-moderation`. Kế thừa [ADR-030](ADR-030-post-comments.md).

## Quyết định

Tận dụng `ai-service` FastAPI để nạp một checkpoint ViSoBERT đã fine-tune trên ViHSD. Post gọi API nội bộ đã xác thực để lấy nhãn dự đoán, ba xác suất, phiên bản mô hình và cờ cắt đầu vào. Flutter tiếp tục dùng API bình luận qua Gateway.

`post-service` áp dụng chính sách `auto-v1` và lưu trạng thái, mức hiển thị, lý do, kết quả AI cùng phiên bản chính sách trong PostgreSQL của Post. Quyền truy cập bài viết, thao tác ẩn của chủ bài và thao tác xóa của tác giả tiếp tục có hiệu lực.

## Phase 2 · Kiểm duyệt tự động với UNKNOWN

Post ghi `UNKNOWN` trước khi gọi AI để chỉ tác giả thấy nội dung trong lúc chờ. Dự đoán `CLEAN` đạt điểm 0,99 trở lên, hoặc `OFFENSIVE` và `HATE` đạt 0,90 trở lên, nhận trạng thái `APPROVED` cùng mức hiển thị tương ứng nếu đầu vào nguyên vẹn. Điểm thấp, nội dung bị cắt hoặc AI không khả dụng giữ `UNKNOWN`.

## Phạm vi hiển thị

Post lưu mức hiển thị do chính sách tự động xác định riêng với kết quả AI. Khi sửa, Post xóa mức hiển thị cũ và phân loại lại phiên bản mới.

- `DEFAULT` hiện `CLEAN` với người có quyền xem bài.
- `EXPANDED` hiện thêm `OFFENSIVE` sau khi người xem chủ động chọn.
- `ALL` hiện thêm `HATE` và chỉ dành cho chủ bài. Giao diện giữ nội dung `HATE` thu gọn cho đến khi chủ bài mở từng bình luận.
- Tác giả xem được bình luận `UNKNOWN` của mình khi chuỗi còn truy cập được. Người xem khác, kể cả chủ bài, không thấy nội dung này trong bất kỳ chế độ nào.

Post xác minh vai trò chủ bài và lọc trước khi phân trang, đếm lượt trả lời hoặc chấp nhận thao tác trong chuỗi. Việc ẩn và xóa được ưu tiên ở cả ba chế độ. Migration 006 gán mức `CLEAN` cho các bình luận `APPROVED` có từ trước, còn migration 007 chuyển các bản còn chờ từ luồng cũ sang `UNKNOWN`.

## Luồng ghi tự động

1. Trong giao dịch ngắn, Post kiểm tra bài và bình luận cha, xử lý gửi trùng, lưu phiên bản ở `UNKNOWN` với lý do `AI_PENDING`. Mỗi lần đổi nội dung tăng phiên bản.
2. Sau commit, Post gọi AI với thời hạn ba giây. Giao dịch ghi ban đầu đã giải phóng khóa.
3. Trong giao dịch mới, Post chỉ áp dụng kết quả cho phiên bản còn hiệu lực. Nếu điểm dưới ngưỡng, văn bản bị cắt hoặc AI không trả kết quả hợp lệ, bản ghi giữ `UNKNOWN` và lưu lý do tương ứng là `LOW_CONFIDENCE`, `TRUNCATED` hoặc `AI_UNAVAILABLE`. Nếu tiến trình dừng giữa hai giao dịch, bản ghi giữ `UNKNOWN` với lý do `AI_PENDING`.

## Hệ quả

Demo dùng một lần gọi AI trong luồng yêu cầu thông thường. Máy trình bày cần có sẵn checkpoint và tokenizer. Khi AI gián đoạn, bình luận mới vẫn được lưu trong trạng thái UNKNOWN. Xem [tiêu chí nghiệm thu v3](../specs/comment-moderation-v3.md).
