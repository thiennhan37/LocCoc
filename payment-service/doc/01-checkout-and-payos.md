# 01 — Checkout và tích hợp PayOS

## 1. Mục tiêu

Tạo checkout link VietQR/PayOS từ Tier đang bán trong `payment_db`, lưu giao dịch pending có thể đối soát, chống request lặp và không tạo giao dịch cho gói miễn phí. Đây là API có side effect thật; không tự động gọi lại PayOS khi chưa có chính sách idempotency.

Implementation hiện tại sử dụng `Idempotency-Key` theo user UUID, cấp `orderCode` từ bảng sequence bền vững, lưu PENDING trước khi gọi PayOS và commit FAILED riêng nếu provider call thất bại. Amount phải là số nguyên VND chính xác; Tier FREE/giá không dương bị từ chối.

## 2. Endpoint contract

### `POST /payments/create-checkout`

- Gateway Bearer authentication bắt buộc.
- `x-user-id`: UUID canonical do Gateway inject; không nhận identity từ body/query và không có numeric default.
- Request body: `{"tierId": <integer>}`; tierId bắt buộc, dương và là ID Tier nội bộ.
- Header `Idempotency-Key`: bắt buộc cho checkout tạo mới, opaque token do client sinh; giới hạn độ dài/ký tự theo DTO. Phạm vi duy nhất là user UUID + key. Cùng key cùng payload trả lại kết quả/order hiện có; cùng key khác tier trả `409 Conflict`.
- Server tự đọc Tier và giá. Client không được gửi `amount`, currency, orderCode, userId, `returnUrl` hay `cancelUrl`.
- Thành công: HTTP 200 với `ApiResponse<CheckoutResponse>` gồm `orderCode`, `checkoutUrl`, `qrCode`, amount chính xác, description và `expiresAt` (ISO-8601 UTC). Không lưu hoặc log QR/link nhạy cảm ngoài nhu cầu cần thiết.
- Tier không tồn tại/không active/giá không hợp lệ: 400 hoặc mã nghiệp vụ đã thống nhất; không gọi PayOS.
- Order generation conflict/idempotency conflict: 409.
- PayOS không sẵn sàng: 502/503 hoặc lỗi an toàn theo chuẩn API; trạng thái transaction được lưu `FAILED`.

### Luồng tạo checkout

1. Validate Bearer/Gateway UUID, tierId và idempotency key.
2. Chuẩn hóa userId UUID; load Tier trong `payment_db`.
3. Từ chối Tier inactive, Tier code `FREE`, `price <= 0`, duration không hợp lệ hoặc giá không biểu diễn chính xác theo đơn vị VND. Không truncate phần lẻ.
4. Với `(userId, idempotencyKey)` đã có:
   - Payload cùng tier và order đã có: trả cùng kết quả nếu checkout URL còn dùng được; nếu cần tạo lại, dùng state machine/reconciliation đã quy định.
   - Payload khác: HTTP 409.
5. Sinh orderCode qua generator nguyên tử, an toàn đa instance/restart, nằm trong giới hạn PayOS. Unique constraint trong DB là bắt buộc; nếu collision phát hiện được, retry generator có giới hạn hoặc trả lỗi an toàn.
6. Trong transaction ngắn, lưu `payment_transactions` với `PENDING`, `PAYOS`, amount server-derived, `user_id` UUID, `tier_id`, `order_code`, idempotency key. Commit trước khi gọi mạng nếu design dùng hai pha.
7. Gọi PayOS với amount chính xác, description theo giới hạn provider và URLs đã cấu hình trên server. Timeout/retry phải được thiết kế để không tạo hai payment link ngoài ý muốn.
8. Link PayOS có `expiredAt` bằng thời điểm tạo checkout + 15 phút; lưu cùng thời điểm vào `payment_transactions.expires_at`. Nếu PayOS tạo link thành công, cập nhật thông tin provider cần đối soát (nếu schema hỗ trợ) trong transaction ngắn, trả response.
9. Nếu PayOS lỗi/time out:
   - Cập nhật transaction thành `FAILED` bằng transaction độc lập (ví dụ bean/service dùng `Propagation.REQUIRES_NEW`) hoặc một transaction bền vững tương đương.
   - Commit FAILED trước khi propagate lỗi ra HTTP.
   - Không đặt `FAILED` rồi throw trong cùng transaction bị rollback.
   - Nếu provider timeout mơ hồ (không biết link đã tạo chưa), không tạo order mới khi retry cùng key; reconcile order với PayOS trước.

   `PAYMENT_CHECKOUT_EXPIRATION_MINUTES` cấu hình thời hạn (mặc định 15); `PAYMENT_CHECKOUT_EXPIRY_SCAN_DELAY_MS` điều chỉnh chu kỳ quét (mặc định 10 giây). Scheduler chuyển PENDING quá hạn thành FAILED; khi đọc order PENDING đã đến hạn, Payment Service kiểm tra PayOS trước và chỉ đánh FAILED nếu provider chưa báo PAID. Một SUCCESS webhook đã được PayOS xác thực vẫn được xử lý nếu tới sau khi job timeout đã ghi FAILED.

Không giữ một transaction DB dài mở trong suốt lời gọi HTTP PayOS. Cần xác định rõ xử lý crash sau khi lưu `PENDING` nhưng trước/sau khi PayOS trả link: retry idempotency hoặc job reconciliation phải xử lý các đơn pending quá hạn.

## 3. Order code không trùng khi có đồng thời

Implementation hiện dùng bảng `payment_order_code_sequence` với khóa `AUTO_INCREMENT` của MySQL làm reservation bền vững. Lúc khởi động, generator seed sequence từ `MAX(payment_transactions.order_code)` hiện có; mỗi order mới insert-and-flush một reservation trong transaction riêng để nhận ID tăng dần. `payment_transactions.order_code` có unique constraint làm lớp bảo vệ cuối. Cách cấp ID không chia timestamp theo giây và tránh collision do request cùng mili-giây/giây hoặc nhiều instance dùng chung database.

Yêu cầu khi vận hành/mở rộng:

- Giữ sequence table và unique constraint trong migration/init schema cho mọi môi trường; không reset sequence khi deploy/restart.
- Đảm bảo seed dữ liệu hiện có chỉ chạy khi cần và mọi order cũ có giá trị dương. Nếu database/schema được nhập dữ liệu ngoài hoặc sequence bị reset, phải đối soát/seed lại trước khi mở checkout.
- Kiểm tra orderCode nằm trong giới hạn PayOS và không tràn kiểu `Long`; xử lý collision hoặc lỗi DB bằng lỗi rõ ràng, không fallback sang timestamp/random không bảo đảm.
- Bổ sung integration test đa thread/instance trên MySQL-compatible DB. Unit test với repository mock chỉ xác minh việc dùng ID reservation, không chứng minh semantics thực của AUTO_INCREMENT/DDL.

## 4. Quy tắc amount và mô tả

- Nguồn giá: `tiers.price`; không lấy từ client hoặc payload redirect.
- PayOS nhận số nguyên VND. Nếu mô hình DB cho phép `DECIMAL(12,2)`, yêu cầu checkout chỉ chấp nhận giá có scale phù hợp (phần lẻ bằng 0) hoặc định nghĩa rõ quy tắc làm tròn đã được Product/Finance phê duyệt; không dùng `longValue()` để âm thầm cắt phần lẻ.
- Lưu cùng giá trị amount đã gửi PayOS để đối chiếu webhook. Ghi rõ đơn vị tiền và provider.
- Description phải deterministic, an toàn và theo giới hạn PayOS; không cho client chèn nội dung tùy ý.
- Không thêm thuế/chiết khấu/phí nếu chưa được mô hình hóa và test.

## 5. Danh sách Tier bán cho user

### `GET /subscriptions/tiers`

- Bearer auth và UUID user theo Gateway.
- Trả danh sách Tier active có thể mua từ catalog bản sao trong `payment_db`.
- Mặc định loại FREE và mọi Tier có `price <= 0` khỏi danh sách checkoutable; nếu giao diện cần hiển thị FREE, có thể trả riêng theo contract nhưng checkout vẫn phải từ chối.
- Chỉ trả các trường công khai như `id`, `code`, `name`, description, price, duration, limits/features theo quyết định sản phẩm. Không trả dữ liệu nội bộ hoặc audit.
- Nguồn catalog cập nhật từ topic `tier.events`; không query `admin_db`.
- Khi nhận `TIER_CATALOG_SNAPSHOT`, đối chiếu toàn bộ catalog với Admin, cập nhật Tier theo ID và vô hiệu hóa mềm mọi Tier Payment-only không còn trong Admin; không xóa cứng để bảo toàn lịch sử giao dịch.

## 6. Trạng thái checkout/API read

### `GET /payments/{orderCode}`

- Chỉ trả giao dịch nếu `payment_transactions.user_id` khớp UUID caller.
- Response tối thiểu: orderCode, amount, status, provider, createdAt/updatedAt, paymentReference nếu an toàn; không trả secret hay raw webhook.
- Order không tồn tại hoặc thuộc user khác: trả 404 để tránh dò giao dịch.
- Response có `expiresAt` để client hiển thị đồng hồ. Đọc không được tự biến transaction `PENDING` thành `SUCCESS`; chỉ webhook xác thực/reconciliation mới quyết định settlement. Khi transaction đã quá hạn, kiểm tra trạng thái PayOS trước khi đánh dấu FAILED.

### `POST /payments/{orderCode}/cancel`

- Chỉ user sở hữu giao dịch mới được hủy; order không tồn tại hoặc thuộc user khác trả 404.
- Payment Service kiểm tra trạng thái mới nhất từ PayOS trước. Chỉ gửi yêu cầu hủy khi PayOS vẫn báo `PENDING`; nếu đã thanh toán thì reconcile theo trạng thái thật, không báo hủy thành công.
- Chỉ chuyển giao dịch cục bộ sang `CANCELLED` khi PayOS xác nhận trạng thái `CANCELLED`. Trạng thái `EXPIRED`/`FAILED` được đồng bộ thành `FAILED`; trạng thái đang xử lý được trả về dưới dạng conflict để client tiếp tục kiểm tra.
- Nếu phản hồi hủy bị lỗi, service truy vấn lại PayOS để xử lý race giữa thanh toán và hủy; lỗi không được biến thành kết quả hủy thành công giả.
- Ứng dụng yêu cầu xác nhận rõ ràng trước khi gọi API. Nút quay lại chỉ điều hướng khỏi màn hình, không thay thế thao tác hủy.

### `GET /payments/history`

- Trả payment transactions của user hiện tại, mới nhất trước.
- Phải phân trang (page/size hoặc cursor) với giới hạn size; không tải toàn bộ bảng.
- Query lọc theo `user_id` lấy từ identity đã xác thực, không nhận `userId` tùy ý từ query.

## 7. Cấu hình PayOS

- PayOS SDK 2.x nhận `client-id`, `api-key`, `checksum-key` từ cấu hình server.
- `return-url`/`cancel-url` chỉ lấy từ config theo môi trường, dùng HTTPS ở production và allowlist host.
- Không log Client ID/API key/checksum key hoặc độ dài của key. Không lưu credential vào transaction, Kafka hoặc response.
- Không xem browser redirect `/payments/success` hay `/payments/cancel` là bằng chứng thanh toán; trạng thái authoritative đến từ webhook hợp lệ.

## 8. Test cases bắt buộc

- User UUID sai/thiếu, tierId thiếu/không dương, Tier không tồn tại/inactive.
- FREE và `price <= 0` không gọi PayOS, không lưu PENDING.
- Giá decimal không hợp lệ bị reject thay vì truncate.
- Hai checkout song song nhận orderCode khác nhau; same idempotency key không tạo order/link thứ hai.
- Hủy chỉ ảnh hưởng giao dịch của caller; không thể hủy giao dịch đã PAID hoặc trạng thái PayOS còn đang xử lý.
- PayOS xác nhận CANCELLED mới cho phép chuyển PENDING cục bộ sang CANCELLED; webhook SUCCESS hợp lệ đến trễ vẫn phải được xử lý.
- PayOS success lưu/return cùng order; provider throw làm trạng thái FAILED tồn tại sau exception.
- Provider timeout không gây duplicate order khi client retry.
- Không cho xem order của user khác; history chỉ chứa caller's UUID và phân trang.
- Mock PayOS/repository/Redis/Kafka; không phụ thuộc network/database thật trong Unit Test.
