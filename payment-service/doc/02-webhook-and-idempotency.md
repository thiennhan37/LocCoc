# 02 — PayOS Webhook, concurrency và idempotency

## 1. Endpoint và response semantics

### `POST /payments/webhook/payos`

Public provider callback; không cần user Bearer token. Gateway không được yêu cầu account auth, nhưng phải áp dụng rate/size limits phù hợp. HMAC verification tại Payment Service là bắt buộc, không thể thay bằng IP allowlist hoặc Gateway header.

Quy ước response:

| Trường hợp | HTTP | Side effect |
|---|---:|---|
| Body không parse được, thiếu trường/chữ ký, chữ ký HMAC không hợp lệ | 400 | Không thay đổi payment/subscription/cache/Kafka |
| Chữ ký đúng, order không hợp lệ hoặc amount mismatch | 400/409 theo contract đối soát | Không kích hoạt entitlement; ghi nhận anomaly an toàn |
| Chữ ký đúng, callback đã xử lý trước đó | 200 | Không tạo thêm subscription/event; ACK replay |
| Thanh toán thành công hợp lệ và DB commit | 200 | PENDING -> SUCCESS, cập nhật subscription và phát event/cache sau commit |
| Thanh toán thất bại/hủy hợp lệ và DB commit trạng thái tương ứng | 200 | Cập nhật FAILED/CANCELLED, không cấp Tier |
| DB deadlock/transient outage/transaction rollback hoặc dependency tạm thời cần PayOS retry | 500 | Không ACK thành công; transaction rollback |

Lỗi chữ ký không bao giờ được trả 200 success. Lỗi DB không được catch rồi biến thành response HTTP 200. Có thể dùng body theo PayOS acknowledgment schema, nhưng HTTP status và body phải nhất quán với ý nghĩa xử lý; kiểm tra hợp đồng retry chính thức của PayOS trước triển khai.

### `POST /payments/webhook/confirm`

Thao tác đăng ký/xác nhận URL webhook với PayOS; không phải callback nhận thanh toán.

- Chỉ role Admin qua API Gateway được gọi.
- Gateway kiểm tra JWT/role và forward đúng trust headers; direct service access bị giới hạn mạng nội bộ và/hoặc internal shared secret.
- Validate URL theo scheme/host allowlist cho môi trường, không nhận URL tùy ý từ user thường.
- Không trả raw credential hoặc provider error nội bộ.

## 2. Xác minh chữ ký và kiểm tra dữ liệu

1. Giới hạn body size và parse JSON qua Jackson.
2. Map thành PayOS SDK 2.x `Webhook`, kiểm tra các trường bắt buộc/format.
3. Verify bằng `payOS.webhooks().verify(webhook)` và checksum key server-side.
4. Không dựa vào `webhook.code == "00"` đơn lẻ; dùng dữ liệu đã verify và mapping status provider đã được kiểm chứng.
5. Lấy `orderCode`, `amount`, `reference`, provider status từ `WebhookData` đã xác thực.
6. Tìm transaction theo orderCode và lấy pessimistic lock trước khi chuyển trạng thái.
7. So amount webhook với `payment_transactions.amount` đã lưu. Vì PayOS amount thường là integer VND, convert sang BigDecimal theo đúng đơn vị, so bằng `compareTo`, không so `double`, không truncate và không chấp nhận currency khác.
8. Kiểm tra transaction provider/status, reference và tier. Unknown order, amount mismatch hoặc trạng thái không hợp lệ không được tạo subscription.
9. Chỉ khi `PENDING` và trạng thái provider xác nhận thành công mới thực hiện chuyển `SUCCESS` và kích hoạt quyền.

Không ghi raw payload/signature vào log. Ghi orderCode, reason code, event/correlation ID và kết quả kiểm tra đã được sanitize.

## 3. State machine

```text
PENDING  -> SUCCESS
PENDING  -> FAILED
PENDING  -> CANCELLED
```

- `SUCCESS`, `FAILED`, `CANCELLED` là terminal cho luồng webhook thông thường.
- Callback trùng cùng kết quả: idempotent, HTTP 200, không phát side effect mới.
- Callback đến muộn mâu thuẫn với terminal state: không ghi đè im lặng; tạo anomaly/đối soát và trả non-retryable response theo chính sách.
- Nếu provider cho phép giao dịch FAILED/CANCELLED chuyển SUCCESS sau khi reconcile, chỉ luồng reconcile có kiểm toán mới được phép chuyển trạng thái.
- Status map phải được lưu lại gồm provider code/reference và timestamp cần thiết để đối chiếu. Không suy diễn mapping provider chỉ từ một code chưa xác minh.

## 4. Pessimistic lock và transaction

### Khóa giao dịch

Repository cung cấp method theo `orderCode` có `@Lock(LockModeType.PESSIMISTIC_WRITE)` và transaction active, tương đương `SELECT ... FOR UPDATE`. Query phải khóa row payment transaction duy nhất qua unique `order_code`.

Trong một DB transaction:

1. Lock transaction.
2. So trạng thái hiện tại; nếu đã xử lý thì return replay result.
3. Verify lại invariants từ database (amount, user/tier, provider).
4. Cập nhật payment state và reference.
5. Tạo hoặc gia hạn subscription theo policy.
6. Ghi outbox event nếu dùng transactional outbox.
7. Commit.

Không thực hiện PayOS HTTP call hoặc publish Kafka đồng bộ trong khi giữ row lock. Cache/Kafka side effects chỉ chạy sau commit hoặc qua outbox/after-commit flow.

### Webhook chạy đồng thời

Hai callback cùng order bị tuần tự hóa bởi row lock. Worker đầu tiên đổi PENDING và commit; worker thứ hai đọc SUCCESS sau khi lấy lock rồi ACK mà không tạo subscription/event mới.

Không chỉ dùng check-then-act (`findByOrderCode` rồi kiểm status không lock), Redis lock đơn lẻ, hoặc in-memory `synchronized`. Unique constraints bảo vệ chống duplicate subscription/outbox theo order/event ở cấp DB.

## 5. Idempotency và side effects

- Source of truth: payment transaction + subscription rows trong `payment_db`.
- `orderCode` unique và transaction row lock là lớp idempotency chính cho callback PayOS.
- Có thể persist provider webhook/event ID nếu PayOS cung cấp ổn định; nếu không, `orderCode + verified state + reference` là deduplication context.
- Subscription do một giao dịch tạo cần có tham chiếu order/unique constraint hoặc một bảng settlement mapping, để DB ngăn tạo hai subscription khi retry/exception.
- Kafka event dùng UUID `eventId`, `eventType`, timestamp UTC, version và typed data; serialization bằng `ObjectMapper`.
- Ưu tiên transactional outbox: cập nhật DB state và insert outbox trong cùng transaction; publisher retry delivery; consumer dedup theo eventId.
- Nếu hiện tại publish trực tiếp, chỉ publish sau commit và phải có reconciliation/retry bền vững. Không log “published” trước khi broker xác nhận.
- Redis write/delete không được quyết định trạng thái thanh toán. Cache failure không rollback SUCCESS đã commit; phải log/retry hoặc cache miss về DB.

## 6. Lỗi và retry

- Sai HMAC: HTTP 400; không retry tự động ở ứng dụng, cảnh báo/telemetry không chứa secret.
- Lỗi parse/validation: HTTP 400.
- Không thấy order: không tạo record từ webhook; phản hồi non-success theo contract để điều tra. Không ACK success-shaped fallback.
- Amount mismatch: reject settlement, tạo audit/anomaly; không sửa amount theo payload.
- Row lock timeout/deadlock/transient DB failure: rollback, HTTP 500; PayOS có thể gửi lại.
- Kafka/Redis lỗi sau DB commit: không làm callback xử lý lần hai; recover từ outbox/retry job.
- Không trả stack trace/provider raw message về client; server log có correlation ID.

## 7. Test bắt buộc

- HMAC hợp lệ và không hợp lệ; sai chữ ký không làm repository/cache/Kafka được gọi.
- Amount bằng, thấp hơn, cao hơn; không chấp nhận precision/currency sai.
- `PENDING -> SUCCESS`, `PENDING -> FAILED`, `PENDING -> CANCELLED`.
- Replay cùng callback chỉ có một settlement/subscription/event.
- Hai worker xử lý đồng thời cùng order chỉ có một worker mutate; kiểm chứng bằng integration test DB lock hoặc test strategy tương đương.
- Unknown order, wrong provider, terminal state conflict và PayOS non-success code.
- Exception DB được ném lên tầng controller thành HTTP 500; không bị catch/ACK 200.
- `POST /payments/webhook/confirm`: thiếu role 403, URL lỗi 400, đúng Admin gọi SDK mock.
- Unit tests mock PayOS, Kafka, Redis; repository lock behavior dùng H2 hoặc database test container khi phù hợp.

## 8. Hiện trạng cần giữ đúng khi sửa

- Controller hiện trả HTTP 400 khi parse payload hoặc `payOS.webhooks().verify(...)` ném exception; `processPaymentWebhook(...)` chạy ngoài nhánh catch verify để lỗi database/transaction được exception handler trả HTTP 500.
- Service khóa row `payment_transactions` theo `orderCode`, so amount với amount đã ghi, bỏ qua webhook replay khi payment đã terminal và chỉ cấp subscription với trạng thái SUCCESS.
- `FAILED` và `CANCELLED` được lưu mà không tạo entitlement; Admin role được kiểm tra cho `/payments/webhook/confirm`.
- Cần xác minh loại exception SDK ném trong `verify()` trước khi coi mọi exception là chữ ký sai; lỗi SDK nội bộ/tạm thời không nên bị ánh xạ thành 400.
- Sau DB commit, Kafka/Redis chưa được bảo vệ bằng transactional outbox bền vững. Giữ lỗi DB có thể retry qua HTTP 500, đồng thời bổ sung cơ chế durable retry cho side effect sau commit để không mất event khi broker lỗi.
