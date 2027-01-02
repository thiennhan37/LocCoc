# ADR-003: PayOS Checkout và kiểm soát thanh toán lặp

## Trạng thái

Đã chấp nhận.

## Quyết định

- Dùng PayOS Java SDK 2.0.1 để tạo link VietQR và xác minh webhook. Flutter mở trang thanh toán do PayOS cung cấp và đọc lại kết quả từ Payment khi quay về app.
- Payment xác minh Bearer với Auth Service và lưu UUID của chủ giao dịch. Các bản ghi có ID số cũ được giữ để đối soát. Giá và kỳ hạn lấy từ danh mục Payment.
- MySQL khóa theo tài khoản khi cấp đơn, và khóa bản ghi đơn khi tạo link hoặc xác nhận thanh toán. Đơn được lưu trước khi gọi PayOS và lần thử lại dùng cùng mã đơn. Mỗi tài khoản có tối đa một đơn đang mở.
- Thanh toán hợp lệ phải khớp mã đơn, số tiền và ID link đã lưu nếu có. Trạng thái giao dịch và kỳ hạn được cập nhật trong cùng giao dịch MySQL. Redis và Kafka nhận cập nhật sau khi commit.
- Webhook hợp lệ được xác nhận bằng HTTP 200, gồm cả đơn kiểm tra do PayOS gửi. Chữ ký không hợp lệ trả HTTP 400. Trang quay lại trình duyệt chỉ cung cấp điều hướng.
