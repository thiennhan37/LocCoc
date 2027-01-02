# Quy chuẩn phát triển — `payment-service`

Tài liệu này là chuẩn bắt buộc khi sửa hoặc mở rộng Payment Service (Spring Boot 3, Java 17, MySQL `payment_db`, Redis, Kafka và PayOS Java SDK 2.x). Dịch vụ xử lý tiền và quyền sử dụng gói; mọi thay đổi phải ưu tiên tính toàn vẹn giao dịch, khả năng đối soát và an toàn khi retry.

## 1. Kiến trúc và ranh giới dịch vụ

- Dùng luồng `Controller -> Service -> Repository / PayOS client / Redis / Kafka`.
- Controller chỉ nhận request, kiểm tra DTO/header, gọi service và chuyển kết quả thành HTTP response. Không chứa nghiệp vụ thanh toán hoặc cập nhật entity trực tiếp.
- `payment-service` sở hữu dữ liệu trong `payment_db`: danh mục Tier bản sao, payment transactions và payment-side subscription records. Không truy cập trực tiếp schema `admin_db`, `auth-service` hoặc `user-service`.
- `admin-service` sở hữu quản trị Tier và subscription override. `payment-service` nhận thay đổi qua Kafka; không dùng chung database hay ghi trực tiếp vào schema của Admin.
- PayOS là nguồn xác nhận kết quả thanh toán. Không nâng gói chỉ dựa vào redirect của trình duyệt, query parameter do client gửi, hoặc request không xác minh chữ ký.
- Dùng constructor injection, dependency bất biến, service stateless; transaction đặt tại service và có ranh giới rõ với lời gọi mạng ngoài.

## 2. Danh tính, xác thực và phân quyền

- `x-user-id` là UUID canonical do Gateway xác thực và inject. Kiểm tra UUID trước khi truy vấn hoặc ghi dữ liệu.
- Tất cả user/admin IDs ở Java, DTO, Kafka event, Redis key và schema là `String` / `VARCHAR(36)`. Cấm `Long`/`BIGINT` cho danh tính và cấm `defaultValue = "1"` hoặc fallback danh tính số.
- Khóa nội bộ như `paymentTransactionId`, `subscriptionId`, `tierId`, `adminSubscriptionId` và `orderCode` có thể dùng kiểu số theo hợp đồng.
- Request thường phải đi qua Gateway với Bearer token; Gateway bỏ header định danh do client tự gửi và thay bằng danh tính đã xác thực. Không coi header tự khai từ kết nối ngoài là đáng tin.
- PayOS webhook là endpoint công khai ở Gateway và được xác thực bằng chữ ký PayOS trong payload, không yêu cầu Bearer token.
- `POST /payments/webhook/confirm` thay đổi cấu hình webhook của merchant, chỉ dành cho Admin. Gateway phải kiểm tra role `ROLE_ADMIN` trước khi proxy. Direct service access phải bị giới hạn mạng nội bộ; nếu có direct access, áp dụng internal gateway credential và kiểm tra role tương đương.
- Tài khoản, role, khóa/mở tài khoản thuộc Auth Service; Payment Service không tự tạo hoặc sửa trạng thái account.

## 3. Cấu hình và bí mật

- Đọc PayOS Client ID, API key, checksum key, callback URLs, DB, Redis và Kafka từ cấu hình ngoài (environment/secret manager).
- Không commit `.env` thật; chỉ cập nhật `.env.example` bằng placeholder. Không ghi secret, checksum, chữ ký, Authorization header hoặc nguyên payload thanh toán nhạy cảm vào log.
- Không log giá trị credential, tiền tố credential hoặc độ dài credential. Log định danh order/user đã được xác thực, event type và kết quả xử lý ở mức cần thiết.
- Không ghi đè environment/System Properties đã được cấp bởi runtime bằng cách nạp `.env` không an toàn.
- Dùng migration có kiểm soát cho schema; production không dựa vào Hibernate `ddl-auto=update`. Dùng `validate` hoặc chế độ phù hợp với migration đã triển khai.

## 4. Checkout, số tiền và order code

- Checkout chỉ chấp nhận Tier tồn tại, đang active và có `price > 0`. Gói FREE hoặc bất kỳ gói nào `price <= 0` không được đưa sang PayOS.
- Giá lấy từ database phía server, không tin amount/tier price từ client. Amount gửi PayOS phải biểu diễn chính xác theo đơn vị VND của hệ thống; không âm thầm truncate phần lẻ.
- `orderCode` phải duy nhất trên toàn hệ thống, kể cả nhiều request đồng thời, nhiều instance và restart. Bắt buộc có unique constraint. Không dùng `System.currentTimeMillis() / 1000L`.
- Generator phải dựa trên bộ đếm/sequence có tính nguyên tử và bền vững qua nhiều instance (ví dụ DB-backed sequence/counter kết hợp timestamp trong giới hạn PayOS hỗ trợ). `AtomicLong` trong một JVM không đủ cho triển khai nhiều instance.
- Commit payment transaction `PENDING` trong transaction riêng trước khi gọi PayOS. Checkout có thể giữ row lock riêng theo user trong thời gian gọi provider để chống tạo song song, nhưng không khóa payment/subscription rows trong transaction chờ HTTP; timeout provider phải được giới hạn cấu hình.
- Nếu gọi PayOS thất bại, phải ghi bền vững `FAILED` bằng một transaction có thể commit độc lập (`REQUIRES_NEW` hoặc service transaction riêng), sau đó trả lỗi phù hợp; không ném exception làm rollback luôn bản ghi FAILED.
- Hỗ trợ idempotency cho request checkout để client retry không tạo nhiều order/payment link ngoài ý muốn. Cùng idempotency key trong phạm vi user phải trả lại kết quả/order đã tạo hoặc trả lỗi xung đột rõ ràng; persist key có unique constraint và thời hạn lưu phù hợp.
- Đồng thời chỉ cho phép một payment link PayOS đang mở trên mỗi user UUID. Khóa checkout theo user phải độc lập với khóa cập nhật subscription; cùng Tier tái sử dụng link còn hạn, đổi Tier chỉ được tạo link mới sau khi PayOS xác nhận link trước đã hủy/kết thúc. Nếu trạng thái là PAID/PROCESSING hoặc không xác định được kết quả hủy thì không tạo payment link khác.

## 5. Trạng thái thanh toán và chống xử lý lặp

- Trạng thái chuẩn tối thiểu: `PENDING`, `SUCCESS`, `FAILED`, `CANCELLED`. Chuyển trạng thái phải được kiểm soát; không cho callback đến muộn làm `SUCCESS` quay về trạng thái thất bại/hủy hoặc cho thanh toán thành công bị áp dụng lần hai.
- Mỗi webhook xử lý theo một transaction DB. Đọc payment transaction bằng `PESSIMISTIC_WRITE` (`SELECT ... FOR UPDATE`) theo `orderCode` trước khi kiểm tra/chuyển trạng thái. Khóa DB được ưu tiên vì đồng bộ cùng transaction cập nhật payment và subscription.
- Idempotency phải an toàn khi webhook lặp hoặc đến song song: chỉ một lần chuyển `PENDING -> SUCCESS` được tạo/gia hạn subscription và phát nghiệp vụ nâng gói. Callback lặp sau khi trạng thái đã commit phải ACK mà không tạo thêm subscription/event.
- Không chỉ dựa vào Redis lock để bảo vệ cập nhật DB. Nếu dùng distributed lock, lock cần token sở hữu, TTL, gia hạn an toàn và fencing/kiểm soát trạng thái DB; unique constraint và DB transaction vẫn là lớp bảo vệ cuối.
- Thiết kế unique key cho PayOS order code và các định danh provider có thể đối soát; không dùng kiểm tra `exists` trước rồi insert như cơ chế chống race duy nhất.

## 6. Webhook PayOS

- Parse payload có kiểm tra cấu trúc, xác minh chữ ký bằng PayOS SDK 2.x/checksum key cấu hình phía server trước mọi side effect.
- Sai chữ ký hoặc payload không hợp lệ: trả HTTP `400`; không cập nhật DB, Redis hay Kafka.
- Sau xác minh, tìm và khóa transaction theo order code; không tìm thấy order là lỗi nghiệp vụ có thể đối soát, không tạo subscription.
- Đối chiếu amount trong webhook với amount đã lưu. So sánh giá trị tiền chính xác (không dùng `double` và không truncate). Sai amount phải bị từ chối, không kích hoạt subscription, đồng thời được log an toàn/đưa vào quy trình đối soát.
- Ánh xạ sự kiện thanh toán thành công, thất bại và hủy sang trạng thái payment tương ứng. Chỉ trạng thái thành công đã xác minh mới kích hoạt subscription.
- Lỗi DB hoặc hạ tầng tạm thời phải làm rollback và trả HTTP `500` để PayOS có thể retry. Không catch rộng rồi trả HTTP `200` cho lỗi chưa commit.
- Callback hợp lệ đã xử lý hoặc replay đã xử lý thành công được ACK theo hợp đồng PayOS; không trả lỗi retry cho cùng một kết quả đã commit.
- Không log toàn bộ raw webhook payload, checksum, dữ liệu ngân hàng hoặc dữ liệu cá nhân. Có thể log order code, event type, reason code và correlation ID.
- API xác nhận URL `POST /payments/webhook/confirm` là thao tác quản trị riêng, không dùng nhầm với callback `/payments/webhook/payos`.

## 7. Subscription, cache và Kafka

- Quy tắc nâng/gia hạn phải tách biệt:
  - Cùng Tier còn hạn: gia hạn từ `current.endDate`, không làm mất thời gian còn lại.
  - Ưu tiên entitlement theo cấp bậc `FREE < PRO < VIP < ENTERPRISE`; hạng cao hơn được active trước, cùng hạng giữ thứ tự mua. Tier code mới chưa khai báo được xếp sau các hạng đã biết.
  - Tier thấp hơn không được thay thế Tier cao hơn đang active. Khi ưu tiên lại, giữ phần còn lại của kỳ active và toàn bộ thời lượng của từng kỳ scheduled; xếp mọi kỳ tiếp theo liên tục, không làm mất hoặc chồng lấn thời gian.
  - Chưa có hoặc đã hết hạn: bắt đầu từ thời điểm thanh toán được xác nhận.
- Không prorate/hoàn tiền; thời gian dư được bảo toàn theo số ngày sử dụng, không quy đổi thành tiền.
- Redis key: `user:{canonicalUserUuid}:tier`. Value là JSON ObjectMapper, tối thiểu `{"tierCode":"PRO","expiresAt":<epochMillis>}`, TTL chính xác 3600 giây. Không lưu chuỗi tier rời.
- Cache chỉ cập nhật sau trạng thái DB được commit hoặc theo cơ chế nhất quán đã định nghĩa. Khi hết hạn, thay Tier hoặc hủy subscription, xóa/cập nhật cache; lỗi Redis được log có kiểm soát, không làm mất giao dịch thanh toán đã commit.
- Mọi Kafka payload được serialize bằng Jackson `ObjectMapper`, không nối chuỗi JSON thủ công. Event envelope:
  ```json
  {
    "eventId": "<uuid-v4>",
    "eventType": "<EVENT_TYPE>",
    "timestamp": "<ISO-8601-UTC>",
    "version": "1.0",
    "data": {}
  }
  ```
- Topic `subscription.events` phát các event tối thiểu `TIER_UPGRADED` và `SUBSCRIPTION_EXPIRED`; event chứa UUID user, ID subscription nội bộ, tier, status và thời điểm hết hạn cần thiết cho consumer.
- Lắng nghe `subscription.events` từ Admin Service (ví dụ `TIER_OVERRIDDEN`) để đồng bộ subscription admin-side vào `payment_db`. Consumer phải validate envelope/data, UUID và tier; upsert idempotent theo `adminSubscriptionId`; không nhân đôi dữ liệu khi Kafka redeliver.
- Đồng bộ Tier catalog từ `tier.events` theo snapshot; event xử lý idempotent theo Tier ID, validate JSON fields và không ghi ngoài `payment_db`.
- Với side effect Kafka gắn với transaction DB, ưu tiên transactional outbox hoặc cơ chế đảm bảo retry/đối soát tương đương để tránh DB commit nhưng event bị mất.

## 8. Hết hạn và API contract

- Scheduled expiry job quét theo batch subscription `ACTIVE` có `endDate <= now` (UTC), khóa hoặc chuyển trạng thái có điều kiện để tránh race với gia hạn/thanh toán.
- Chỉ phát `SUBSCRIPTION_EXPIRED` cho các row thực sự chuyển trạng thái. Việc rerun job phải idempotent. Xóa cache theo UUID, phát event sau commit/outbox.
- User chỉ xem payment/subscription gắn với UUID của chính họ. `GET /payments/{orderCode}` không được tiết lộ giao dịch người khác; trả `404` hoặc phản hồi không phân biệt tồn tại theo chính sách bảo mật.
- Endpoint tối thiểu cần đặc tả: `GET /subscriptions/tiers`, `GET /payments/{orderCode}`, `GET /payments/history`; giữ nhất quán với `POST /payments/create-checkout`, `GET /subscriptions/me`, `GET /subscriptions/history` và webhook hiện có.
- Request DTO dùng Jakarta Validation; mã lỗi và ApiResponse phải nhất quán. Validation/UUID sai là `400`, không có quyền là `401/403`, tài nguyên không thuộc user được xử lý theo chính sách `404/403`, lỗi hạ tầng là `5xx`.

## 9. Kiểm thử bắt buộc

- Mọi thay đổi nghiệp vụ phải có Unit Test JUnit 5 + Mockito. Mock PayOS SDK, repository, Redis, Kafka và clock/ID generator; test chạy độc lập, không cần PayOS/MySQL/Redis/Kafka thật.
- Bao phủ: checkout FREE, UUID sai, order code đồng thời/duy nhất, rollback/ghi FAILED khi PayOS lỗi, chữ ký sai, amount mismatch, payment success/failure/cancel, callback trùng và callback đồng thời, subscription renew/upgrade/expiry, quyền sở hữu order, Redis JSON + TTL 3600, Kafka envelope và consumer deduplication.
- Controller/API thay đổi cần MockMvc test cho status, body, validation, authentication/role boundary và quyền sở hữu resource.
- Dùng H2 `MODE=MySQL` khi cần test JPA/query/migration; nếu cần thêm test dependency, làm trong implementation phase cùng với manifest update.
- Chạy `mvnw test` trước khi hoàn tất; báo riêng các test không chạy được và lý do. Không coi compile thành công là đủ.

## 10. Hiện trạng implementation và các việc còn lại

Tài liệu chi tiết được chia theo [00-architecture-and-security.md](../doc/00-architecture-and-security.md), [01-checkout-and-payos.md](../doc/01-checkout-and-payos.md), [02-webhook-and-idempotency.md](../doc/02-webhook-and-idempotency.md) và [03-subscription-lifecycle.md](../doc/03-subscription-lifecycle.md). Các quy tắc ở trên là tiêu chuẩn đích; không được hiểu mô tả một tính năng là bằng chứng rằng mọi tiêu chí production đã được xác minh.

Hiện đã có:

- Checkout chỉ chấp nhận Tier active có giá dương và chuyển đổi amount thành VND nguyên chính xác.
- `orderCode` được cấp từ bảng MySQL auto-increment reservation, khởi tạo vượt quá order code lịch sử, đồng thời payment transaction có unique constraint.
- Payment PENDING được lưu trước khi gọi PayOS; ghi checkout result và FAILED dùng transaction độc lập.
- Webhook verify PayOS, khóa transaction bằng pessimistic lock, đối chiếu amount và chuyển trạng thái `SUCCESS` / `FAILED` / `CANCELLED`; lỗi xử lý DB được để thành HTTP 500.
- API Tier catalog, tra payment theo orderCode và lịch sử payment phân trang đã có. Expiry scheduler, subscription cycle, cache JSON TTL 3600s và consumer Tier/override cũng đã có.

Các khoảng trống/rủi ro cần xử lý hoặc xác minh trước production:

- Kafka được gửi trực tiếp/after-commit, chưa có transactional outbox/inbox bền vững; cần retry, dedup eventId và xử lý event cũ đến sau để tránh mất hoặc ghi đè đồng bộ.
- `GET /subscriptions/history` hiện trả danh sách entity không phân trang. `GET /subscriptions/me` cần kiểm tra chính sách khi bản ghi ACTIVE mới nhất đã hết hạn nhưng còn bản ACTIVE cũ hơn.
- Unit tests mock order-code repository không chứng minh tính duy nhất khi nhiều request/instance thật; cần integration test dùng MySQL hoặc database tương đương cho cấp sequence và pessimistic lock.
- Các cài đặt đã tồn tại cần migration có kiểm soát; xác minh production không chạy với `ddl-auto=update`, `show-sql` hoặc credential PayOS mặc định.
- Webhook controller hiện phân loại exception từ SDK verify thành HTTP 400; xác minh SDK chỉ ném các lỗi xác thực/payload ở nhánh này, nếu không phải tách lỗi provider nội bộ để trả 5xx.
