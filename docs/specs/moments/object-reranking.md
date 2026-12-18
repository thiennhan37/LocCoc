# Truy vấn đối tượng trong Khoảnh khắc

Sau khi bóc ngày tháng, tách cụm danh từ Việt và Anh, ưu tiên cụm dài, chuẩn hóa Unicode và giữ dấu khi phân biệt từ mơ hồ. Một ảnh khớp khi có đủ các đối tượng của câu trong bằng chứng cùng ảnh. Giữ hạng nền cho các trường hợp thiếu bằng chứng. Không dùng nhãn COCO để tính điểm. Tái sử dụng công việc mô tả nền và cặp asset/version, không gọi thêm nhà cung cấp trong lúc tìm kiếm.

## Hành vi tại Post

1. Chạy tìm kiếm ngữ nghĩa và metadata, gộp RRF và xác nhận lại quyền truy cập, trạng thái ảnh, phiên bản, bộ lọc như trước. Chỉ xếp lại khi tìm kiếm ngữ nghĩa khả dụng.
2. Tách đối tượng từ câu gốc sau khi chuẩn hóa NFC, chữ thường và ranh giới từ. Ưu tiên cụm dài nhất, bỏ trùng và bỏ qua các mẫu phủ định, lựa chọn đã nhận diện. Ví dụ “xe đạp và cún” yêu cầu cả `bicycle` và `dog`. Các cụm không dấu dễ nhầm như “cho”, “voi” cần ngữ cảnh.
3. Lấy nhãn hiện hành bằng một truy vấn cho tối đa 50 ảnh đầu. Đối chiếu nhãn chủ thể, vật nền, nhóm, câu mô tả, chú thích và thẻ trên cùng một ảnh. Bỏ qua JSON mô tả hỏng hoặc sai phiên bản. Với ảnh đủ bằng chứng, cộng 0,20/61 cho một vật hoặc 0,45/61 cho từ hai vật trở lên. Đây là thông số cố định trước phép đối chứng. Sắp xếp ổn định rồi áp dụng giới hạn người dùng, để các trang có cùng thứ tự đầu danh sách.

## Cấu hình và dữ liệu cũ

Post bật `SEARCH_OBJECT_RERANK_ENABLED` mặc định. Đặt thành `false` để dùng thứ tự cũ. Cờ này độc lập với nhánh RRF toàn album `SEARCH_DESCRIPTION_WEIGHT` và ngưỡng thử `SEARCH_MIN_FUSED_SCORE`, cả hai mặc định bằng 0. Tắt tạo mô tả bằng `IMAGE_DESCRIPTION_ENABLED=false` trên Post và AI. Khi tìm kiếm ngữ nghĩa bật và cờ mô tả chưa được đặt, mỗi ảnh mới có thêm một tác vụ nền gọi Flash-Lite. Dịch vụ AI áp dụng cả hạn mức chung và hạn mức mô tả (mặc định 20 lượt/ngày, 5 lượt/phút).

Ảnh cũ vẫn tham gia tìm kiếm và có thể dùng chú thích, thẻ hoặc mô tả hiện có. Không tự xếp lịch mô tả hàng loạt. [Script backfill theo album](../../../scripts/backfill-image-descriptions.sql) hỗ trợ đếm trước và tạo việc theo tài khoản, album cụ thể. [Schema v1](../../../post-service/migrations/003-image-descriptions.sql) cần có trên cơ sở dữ liệu đã triển khai.

## Đo lường

Đối chứng qua Gateway trên 160 ID có tệp nhãn đầu tiên theo thứ tự tăng dần của COCO val2017. Mỗi ý định trong coco_queries.tsv dùng một cách hỏi, xen kẽ câu gốc và câu thay thế bỏ dấu. Chốt trước khi thu điểm. Dùng cùng vector, mô tả, giới hạn và thứ tự ảnh cho hai cấu hình. Báo cáo Top-1, P@3, Recall@10, nDCG@10, lỗi trả rỗng, lỗi trả ảnh và p50/p95. Tính riêng câu một vật, hai vật và độ chênh ghép cặp theo ý định. Không điều chỉnh tham số theo kết quả kiểm thử.
