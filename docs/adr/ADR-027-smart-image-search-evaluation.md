# ADR-027 · Đánh giá xếp hạng tìm ảnh theo chủ thể

Ngày 14/12/2026. Quyết định áp dụng cho thử nghiệm.

Dùng hai phép đo. Album Unsplash của dự án dùng Gemini thật để kiểm tra nhánh tiếng Việt, nhánh dịch và mô tả lúc lập chỉ mục. Tập CIFAR-100 lớn hơn dùng bộ mã hóa CLIP cục bộ và bộ phân loại chủ thể học từ ảnh tham chiếu riêng để kiểm tra khả năng khái quát. Nhãn công bố chỉ dùng để chia mẫu, huấn luyện trên ảnh tham chiếu và chấm điểm. Pipeline không đọc nhãn thật của ảnh trong album khi xếp hạng.

Chọn trọng số và ngưỡng trên validation theo nhóm ý định. Mục tiêu chọn cấu hình là trung bình của nDCG@10, tỷ lệ từ chối đúng truy vấn trống và tỷ lệ giữ được kết quả cho truy vấn có đáp án. Khi hòa ưu tiên nDCG rồi cấu hình đơn giản hơn. Báo riêng cả ba thành phần, cùng P@3, Recall@10 và tỷ lệ bỏ sót. Chỉ so trực tiếp các biến thể trong cùng một album, bộ mã hóa và ngân sách ứng viên. Dùng tập test một lần sau khi khóa cấu hình.

Tập lớn dùng 24 chủ thể có ảnh, tám chủ thể vắng mặt và sáu truy vấn nhóm. Mỗi chủ thể có ảnh đóng góp mười ảnh. Tách cách viết theo cùng ý định khi chia tập. So thêm mô hình hồi quy logistic nếu có đủ ví dụ ở tập huấn luyện. Để xem xét bật mặc định, cần bằng chứng trên pipeline Gemini ở quy mô đại diện, gồm truy vấn trống, độ trễ qua Gateway và lỗi dịch vụ.
