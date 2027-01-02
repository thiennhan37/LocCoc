# PayOS Checkout và Webhook

## Luồng nâng cấp từ Hồ sơ trên Mobile

Người dùng mở **Cá nhân → Nâng cấp tài khoản**, chọn Gold hoặc VIP, kiểm tra giá và kỳ hạn, rồi mở link PayOS trong trình duyệt. Flutter tái sử dụng phiên IAM hiện tại và làm mới trạng thái khi quay lại app.

| API qua Gateway | Hợp đồng |
| --- | --- |
| `GET /subscriptions/plans` | Trả gói Gold và VIP đang bán, gồm ID, mã, tên, giá VND và số ngày |
| `GET /subscriptions/me` | Trả gói đang hoạt động của tài khoản đăng nhập hoặc `data: null` |
| `GET /subscriptions/history` | Trả lịch sử gói của tài khoản đăng nhập |
| `POST /payments/create-checkout` | Body `{ "tierId": 2 }`, trả mã đơn, số tiền, trạng thái và link PayOS khi đã có |
| `GET /payments/current` | Trả đơn gần nhất và đối chiếu với PayOS khi còn chờ |
| `GET /payments/success`, `GET /payments/cancel` | Hiển thị hướng dẫn quay lại LocCoc |
| `POST /payments/webhook/payos` | Nhận và xác minh thông báo từ PayOS |

Payment xác minh Bearer tại `GET /auth/me` qua `AUTH_SERVICE_URL`. Giá và kỳ hạn lấy từ `payment_db.tiers`. Danh mục hiển thị `PRO` là Gold khi chưa có gói `GOLD` đang bán. Các khoản tiền được ghi nhận bằng số nguyên VND.

## Tạo đơn và xác nhận

Payment lưu một đơn mở theo UUID tài khoản trước khi gọi PayOS. Lần thử lại dùng cùng mã đơn. Mã đơn và số tiền lấy từ giao dịch đã lưu. Khi PayOS đã tạo link nhưng phản hồi bị gián đoạn, Payment truy vấn lại theo mã đơn.

Payment xác minh webhook bằng PayOS Java SDK rồi kiểm tra mã đơn, số tiền và ID link. Một webhook hợp lệ cho mã đơn thử của PayOS được xác nhận mà không ghi nhận giao dịch. Webhook sai chữ ký trả HTTP 400. Endpoint đọc trạng thái cũng có thể xác nhận thanh toán khi API PayOS báo đã nhận đủ tiền. Hai đường xác nhận dùng cùng giao dịch MySQL để tránh cộng kỳ hạn hai lần. Sau khi commit, Payment cập nhật Redis và gửi sự kiện Kafka.

URL quay lại chỉ dùng để điều hướng. Flutter chỉ hiển thị giao dịch thành công khi Payment trả trạng thái đã xác nhận.

## Cấu hình

Để thử thanh toán thật, cấu hình các biến `PAYOS_CLIENT_ID`, `PAYOS_API_KEY`, `PAYOS_CHECKSUM_KEY`, `PAYOS_RETURN_URL` và `PAYOS_CANCEL_URL` trên máy chạy Payment. Khi dùng webhook, cấu hình callback PayOS trỏ tới `POST /payments/webhook/payos` trên Gateway có thể truy cập. Danh mục và gói hiện tại vẫn có thể xem trước khi cấu hình thông tin kênh PayOS.

Nếu dữ liệu mẫu trong volume MySQL cũ bị lỗi dấu tiếng Việt, chạy [script sửa danh mục](../../../docker/mysql/repair-legacy-tier-text.sql) với kết nối `utf8mb4` trên `payment_db` và `admin_db`. Script chỉ sửa các tên và mô tả mặc định khớp với lỗi mã hóa cũ.
