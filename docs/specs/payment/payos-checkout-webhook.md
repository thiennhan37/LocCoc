# PayOS Checkout và Webhook

## Luồng nâng cấp từ Mobile

Người dùng mở **Cá nhân → Nâng cấp tài khoản**, chọn Gold hoặc VIP, xem giá và kỳ hạn do Payment Service trả về rồi mở link PayOS. Flutter dùng phiên IAM hiện tại và làm mới trạng thái khi người dùng quay lại ứng dụng.

| API qua Gateway | Hợp đồng |
| --- | --- |
| `GET /subscriptions/plans` | Trả các gói Gold và VIP đang bán, gồm ID, mã, tên, giá VND và số ngày |
| `GET /subscriptions/me` | Trả gói đang hoạt động hoặc `data: null` |
| `GET /subscriptions/history` | Trả lịch sử gói của tài khoản đăng nhập |
| `POST /payments/create-checkout` | Nhận `tierId`, trả mã đơn, giá, trạng thái và link PayOS |
| `GET /payments/current` | Đọc đơn gần nhất, đối chiếu trạng thái với PayOS nếu đơn còn chờ |
| `GET /payments/success`, `GET /payments/cancel` | Chỉ hiển thị hướng dẫn quay lại LocCoc |
| `GET /payments/{orderCode}?verifyProvider=true` | Đối chiếu trạng thái PayOS cho đơn của người gọi |
| `POST /payments/{orderCode}/cancel` | Yêu cầu hủy đơn đang chờ và chỉ trả trạng thái cuối sau khi PayOS xác nhận |
| `POST /payments/webhook/payos` | Nhận và xác minh thông báo từ PayOS |

Payment xác minh Bearer bằng cách gọi Auth Service `/auth/me` qua `AUTH_SERVICE_URL`. Giá và kỳ hạn được đọc từ catalog trong `payment_db`; ứng dụng không gửi số tiền. Nếu chưa có Tier `GOLD` đang bán, API hiển thị Tier `PRO` dưới mã Gold. Các khoản tiền được tạo bằng số nguyên VND.

## Tạo checkout và idempotency

Payment lưu giao dịch `PENDING` với UUID tài khoản, Tier, số tiền và thời hạn trước khi gọi PayOS. Mặc định link hết hạn sau 15 phút (`PAYMENT_CHECKOUT_EXPIRATION_MINUTES`); `expiresAt` trả về từ máy chủ là mốc đếm ngược. Mã đơn lấy từ sequence trong MySQL.

Mỗi tài khoản chỉ được có một link đang mở:

- Thử lại cùng Tier sẽ tái sử dụng link PayOS hiện có.
- Khi yêu cầu Tier khác, Payment chỉ tạo link mới sau khi PayOS xác nhận link trước đã hủy hoặc kết thúc; trạng thái không rõ, đang xử lý hoặc đã thanh toán sẽ chặn yêu cầu mới.
- Header `Idempotency-Key` có thể được gửi để lặp lại cùng yêu cầu một cách ổn định. Nếu không có, Payment tạo key cho yêu cầu; quy tắc một link mở vẫn áp dụng.

Nếu gọi PayOS thất bại sau khi đã ghi giao dịch, Payment ghi nhận lỗi thay vì trả một checkout thành công giả. Khi tạo link có thể đã thành công ở PayOS nhưng phản hồi bị gián đoạn, lần thử lại sẽ truy vấn theo mã đơn để khôi phục link đã tạo.

## Xác nhận thanh toán và cấp quyền

Webhook cần chữ ký hợp lệ theo PayOS SDK và dữ liệu tiền tệ VND. Payment khóa giao dịch theo mã đơn, so sánh số tiền đã xác minh với số tiền lưu trong MySQL, rồi chuyển trạng thái. `SUCCESS` kích hoạt hoặc gia hạn subscription và ghi event outbox trong cùng luồng xử lý; `FAILED` và `CANCELLED` không cấp quyền. Webhook lặp được xử lý theo trạng thái giao dịch, không cộng kỳ hạn lần nữa. Khi dịch vụ chưa cấu hình thông tin PayOS, webhook trả HTTP 503; lỗi dữ liệu/chữ ký trả HTTP 400; lỗi xử lý nội bộ được để thành HTTP 500 để PayOS có thể thử lại.

`GET /payments/current` và `GET /payments/{orderCode}?verifyProvider=true` cũng có thể đối chiếu trạng thái với PayOS. Chỉ khi provider xác nhận đã nhận đủ số tiền thì giao dịch mới được xử lý như `SUCCESS`. Callback URL và thao tác đóng trình duyệt không tự xác nhận thanh toán.

## Hủy, hết hạn và trạng thái

- `CANCELLED`: PayOS đã xác nhận hủy link.
- `FAILED`: giao dịch thất bại hoặc link hết hạn mà chưa được xác nhận thanh toán.
- Đóng trang hoặc quay lại ứng dụng không đồng nghĩa với hủy; người dùng cần dùng thao tác hủy rõ ràng nếu muốn yêu cầu hủy.
- Việc hủy truy vấn PayOS trước và sau yêu cầu hủy để xử lý race giữa thanh toán và hủy. Nếu trạng thái còn mơ hồ, Payment không tuyên bố hủy thành công.
- Tác vụ định kỳ đánh dấu các giao dịch `PENDING` hết hạn thành `FAILED`; một `SUCCESS` hợp lệ đến muộn từ PayOS vẫn có thể cấp quyền theo xử lý webhook.

## Cấu hình vận hành

Để thử thanh toán thật, cấu hình `PAYOS_CLIENT_ID`, `PAYOS_API_KEY`, `PAYOS_CHECKSUM_KEY`, `PAYOS_RETURN_URL` và `PAYOS_CANCEL_URL` trên máy chạy Payment. Khi dùng webhook, callback PayOS phải trỏ đến `POST /payments/webhook/payos` qua Gateway có thể truy cập. Webhook confirmation cần phiên Bearer của tài khoản Admin đã được Auth Service xác minh.

Các Tier trong volume MySQL cũ không tự thay đổi khi nội dung seed trong SQL được cập nhật. Nếu dữ liệu tên/mô tả mẫu trong volume cũ bị lỗi encoding, có thể chạy [script sửa danh mục](../../../docker/mysql/repair-legacy-tier-text.sql) trên `payment_db` và `admin_db`.
