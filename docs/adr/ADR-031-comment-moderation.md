# ADR-031 · Kiểm duyệt bình luận bằng ViSoBERT

Đã nghiệm thu bản trước (auto-v1) cho demo v3 trên nhánh `feature/comment-moderation`. Quyết định triển khai cho môi trường thật đang mở. Kế thừa [ADR-030](ADR-030-post-comments.md).

## Mô hình chính cho demo ngày 30/12/2026

Dùng LocCoc-HSD `loccoc-hsd-v1.2@visobert-v12-colab-10e-01-epoch-02` với chính sách `auto-v3`. FastAPI kiểm tra SHA-256 của năm tệp, nhận văn bản gốc sau khi Post cắt khoảng trắng hai đầu và giới hạn 128 token. Post chỉ nhận đúng phiên bản và phân phối hợp lệ. Nhãn có điểm cao nhất đạt yêu cầu khi `CLEAN ≥ 0.80`, `OFFENSIVE ≥ 0.72` hoặc `HATE ≥ 0.78` theo ngưỡng của chính nhãn. Đầu vào bị cắt luôn giữ `UNKNOWN`. Các quyết định đã lưu giữ phiên bản chính sách của chúng, gồm `manual-v1`, `auto-v1` và `auto-v2`.

`auto-v2` là mốc lịch sử dùng LocCoc-HSD v1.0 epoch 7 với ngưỡng `0.9972832202911377 / 0.90 / 0.90`. Trên validation, epoch 7 cho ít vi phạm lọt nhất (116/855) khi hiện 1.669/1.854 CLEAN. [Nghiệm thu epoch 7](../guides/moderation-epoch-07/readme.md)

FastAPI chạy một lượt S1 trước khi nhận yêu cầu. Post giữ `UNKNOWN` nếu phiên bản không khớp (`MODEL_VERSION_MISMATCH`), dữ liệu dự đoán sai hợp đồng (`INVALID_PREDICTION`) hoặc không nhận được phản hồi có thể đọc (`AI_UNAVAILABLE`). Entity ghi rõ phiên bản cho mỗi lần tạo hoặc sửa. Giữ mặc định SQL của migration 007 để không thay đổi cơ sở dữ liệu cũ.

## Quyết định

### Xác nhận và yêu cầu xem xét trong auto-v4

Post giữ quyền quyết định đăng theo từng phiên bản nội dung. Bình luận OFFENSIVE và UNKNOWN dưới ngưỡng với `P(HATE) < 0.10` cần tác giả xác nhận trước khi vào chế độ xem mở rộng. Bình luận mới được dự đoán HATE bị giữ ở mọi chế độ xem của người khác. Bản đã ghi theo chính sách cũ giữ lịch sử cho đến khi được sửa.

Yêu cầu xem xét lưu riêng theo cặp bình luận và phiên bản. Dùng quyền admin và hàng chờ hiện có để gán nhãn, giữ bản nội dung tại thời điểm yêu cầu. Chỉ phiên bản hiện hành có thể được chuyển sang trạng thái cho phép tác giả đăng sau khi xem xét. Điểm 0,10 là ngưỡng thử nghiệm đã kiểm tra ngoại tuyến trên v1.2 epoch 2.

Tận dụng `ai-service` FastAPI để nạp checkpoint ViSoBERT đã tinh chỉnh trên ViHSD sau lọc và dữ liệu LocCoc tổng hợp. Post gọi API nội bộ đã xác thực để lấy nhãn dự đoán, ba xác suất, phiên bản mô hình và cờ cắt đầu vào. Flutter tiếp tục dùng API bình luận qua Gateway.

`post-service` áp dụng chính sách `auto-v3` và lưu trạng thái, mức hiển thị, lý do, kết quả AI cùng phiên bản chính sách trong PostgreSQL của Post. Quyền truy cập bài viết, thao tác ẩn của chủ bài và thao tác xóa của tác giả tiếp tục có hiệu lực.

## Phase 2 · Kiểm duyệt tự động với UNKNOWN

Post ghi `UNKNOWN` trước khi gọi AI để chỉ tác giả thấy nội dung trong lúc chờ. Dự đoán đạt ngưỡng của nhãn có điểm cao nhất nhận trạng thái `APPROVED` cùng mức hiển thị tương ứng nếu đầu vào nguyên vẹn. Điểm thấp, nội dung bị cắt hoặc AI không khả dụng giữ `UNKNOWN`.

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

## Thử nghiệm sau Phase 4

Lượt gốc fine-tune `uitnlp/visobert` trên ViHSD và xuất epoch 2 của `loccoc-visobert-55132c767b`. Thí nghiệm hiển thị khoảng 90% CLEAN dùng checkpoint này làm mốc. Chọn checkpoint và ngưỡng riêng bằng dev, khóa trước khi đánh giá trên test và unseen. Các lô tổng hợp LocCoc được lưu riêng, chỉ bổ sung vào train theo cấu hình notebook và ghi số mẫu cùng SHA-256 trong kết quả. [Thiết kế thử nghiệm](../specs/vihsd-loccoc.md#thử-nghiệm-từ-epoch-2)

Lượt ViHSD + v2/v3 đã hoàn tất. Ở cùng 1.714 CLEAN hiển thị trên dev, epoch 2 lọt 90 vi phạm, epoch 4 tốt nhất trong lượt mới lọt 100. Epoch 2 tiếp tục là mốc nghiên cứu. Cần kết quả trên tập LocCoc thật có nhãn độc lập và kết quả đối chứng để đánh giá tác động của phần dữ liệu bổ sung. [Kết quả Colab](../specs/vihsd-loccoc.md#kết-quả-lượt-vihsd--v2v3)

Bản demo cũ phục vụ checkpoint `a11680d4` và Post áp dụng `auto-v1`. Khi có quyết định triển khai một ứng viên mới, bản xuất cần tokenizer, nhãn, phiên bản và SHA-256 riêng để cập nhật danh sách tệp được tin cậy trong `ModerationModel`. [Đặc tả demo](../specs/comment-moderation-v3.md)

## Thực nghiệm LocCoc-HSD v1.0

Lượt mới bắt đầu từ ViSoBERT pretrained và đầu phân loại ba nhãn khởi tạo mới. Cố định dữ liệu, chạy đủ 10 epoch, chọn checkpoint và ngưỡng bằng validation rồi mới chấm test. Lưu trạng thái để tiếp tục trên Drive theo từng lượt. Báo cáo tách kết quả theo nguồn để thấy tác động của tỷ lệ nhãn tổng hợp. [Quy trình LocCoc-HSD](../specs/vihsd-loccoc.md#loccoc-hsd-v10)

## Xác nhận quyết định

Ngày 30/12/2026, hai lượt Pixel 9 đạt 64/64 mốc, gồm khởi động lại Auth, User, Gateway, Post và FastAPI giữa hai lượt. Cả 14 dự đoán S1–S7 trong PostgreSQL khớp phiên bản và chính sách. Giữ epoch 7 làm mô hình demo. Tách quyết định triển khai rộng vì test gộp còn lọt 316/1.439 vi phạm và thiếu bình luận LocCoc thật có nhãn độc lập. [Biên bản](../specs/comment-moderation-v3.md#nghiệm-thu-epoch-7)
