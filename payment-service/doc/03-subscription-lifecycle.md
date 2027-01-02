# 03 — Subscription lifecycle, hết hạn và đồng bộ

## 1. Nguồn dữ liệu và trách nhiệm

- `payment_db.user_subscriptions` là read/write model do Payment Service sở hữu cho giao dịch PayOS và truy vấn của client.
- `admin-service` là chủ sở hữu thao tác quản trị/override trong `admin_db`; Payment Service không ghi trực tiếp database Admin.
- `payment-service.tiers` là catalog bản sao do Admin phát `tier.events` cập nhật. Checkout chỉ dùng Tier active đã đồng bộ vào `payment_db`.
- Auth Service sở hữu account status và role; Subscription Service không tự thay đổi account.
- Identity trong tất cả DB/event/cache là UUID string; IDs của Tier/subscription vẫn là số nội bộ.

## 2. Subscription state và business policy

Status tối thiểu: `ACTIVE`, `SCHEDULED`, `EXPIRED`, `CANCELLED`, `REPLACED`. `SCHEDULED` là thời gian gói đã thanh toán nhưng đang được giữ lại để dùng sau gói mới; `ACTIVE` không được có `endDate <= now`.

### Tạo mới và gia hạn

- Chưa có subscription active còn hạn: tạo bản ghi ACTIVE bắt đầu tại thời điểm payment verified/override được chấp nhận, endDate = startDate + durationDays.
- Gia hạn cùng Tier còn hạn: giữ nguyên startDate; endDate mới = current endDate + durationDays. Các gói `SCHEDULED` phía sau cũng được dời tương ứng để không chồng lấn.
- Subscription cũ đã hết hạn: đánh dấu `EXPIRED`; subscription mới bắt đầu tại thời điểm thanh toán, không cộng khoảng thời gian hết hạn.
- Cập nhật payment SUCCESS và subscription phải cùng transaction; subscription không thể được tạo từ request client hoặc redirect browser.

### Ưu tiên Tier và xếp lịch thời gian đã mua

Các entitlement đã thanh toán được sắp theo cấp bậc `FREE < PRO < VIP < ENTERPRISE`; gói hạng cao hơn dùng trước, còn các gói cùng hạng giữ thứ tự mua. Tier code mới chưa có trong bảng ưu tiên được xếp sau các hạng đã biết cho đến khi được khai báo.

1. Khi có Tier cao hơn đang chờ trong khi Tier thấp hơn còn active, kích hoạt Tier cao hơn ngay; chuyển phần thời gian chưa dùng của Tier thấp hơn thành `SCHEDULED` sau đó.
2. Mua Tier thấp hơn không thay thế Tier cao hơn đang active. Kỳ mới được xếp vào sau các kỳ cao hơn.
3. Giữ nguyên toàn bộ thời lượng đã thanh toán: phần còn lại của một kỳ `ACTIVE` được tính từ thời điểm sắp xếp; kỳ `SCHEDULED` giữ nguyên toàn bộ thời lượng. Ví dụ có 1 kỳ VIP và 2 kỳ PRO đã thanh toán thì dùng VIP trước, sau đó dùng đủ cả hai kỳ PRO.
4. Các giai đoạn được nối tiếp theo lịch mới, không chồng lấn hoặc làm mất ngày. Không prorate/hoàn tiền và không sửa giao dịch thanh toán hoặc `subscription_cycles`.
5. Gia hạn cùng Tier vẫn cộng thời lượng vào kỳ hiện hành; sau đó áp dụng lại thứ tự ưu tiên để các kỳ cao hơn đang chờ không bị đặt sau Tier thấp.

Lưu một `subscription_cycles` row cho mỗi payment thành công, unique theo `orderCode`; gia hạn cùng Tier có `cycleStart = current.endDate`, còn Tier mới bắt đầu tại thời điểm xác nhận. `user_subscriptions` là lịch entitlement hiện hành; `subscription_cycles` giữ dấu vết payment/cycle gốc.

Payment webhook, Payment expiry, đọc subscription hiện tại và Payment-side xử lý Admin override tuần tự hóa thay đổi theo UUID user qua row trong `subscription_user_locks`, sau đó khóa các subscription liên quan trong cùng transaction. Admin Service có database riêng; không giả định lock này tuần tự hóa trực tiếp các request override đồng thời trong `admin_db`.

### Cancel/Failed

- Payment FAILED/CANCELLED không tạo entitlement.
- Hủy subscription là state change có kiểm soát; nếu hỗ trợ tự hủy/auto-renew, định nghĩa rõ quyền caller, thời điểm kết thúc, refund và idempotency trước khi triển khai.
- Terminal subscription không được tự quay về ACTIVE do event cũ đến trễ.

## 3. API subscription

Các endpoint user đều yêu cầu Gateway Bearer và dùng UUID caller từ `x-user-id`; không nhận userId tùy ý để đọc dữ liệu.

### `GET /subscriptions/tiers`

Trả danh sách catalog active có thể mua; chỉ dữ liệu công khai. Nguồn là `payment_db.tiers` đã đồng bộ từ `tier.events`. Tier FREE/price <= 0 có thể được trả cho màn hình thông tin nếu sản phẩm cần, nhưng không bao giờ checkout được.

### `GET /subscriptions/me`

API khóa user, xử lý rollover đến hạn và ưu tiên lại các entitlement chưa hết hạn, rồi trả subscription `ACTIVE` còn hạn hoặc `data: null`; không được cấp quyền từ row đã hết hạn.

Khi gói `ACTIVE` hết hạn, service chuyển nó thành `EXPIRED`, kích hoạt Tier ưu tiên cao nhất trong các gói đã đến hạn, xếp lại các kỳ còn lại, cập nhật cache và phát event. Thời lượng đầy đủ của các kỳ đã mua được giữ nguyên.

### `GET /subscriptions/history`

Yêu cầu: trả các bản ghi của caller, mới nhất trước, có pagination/limit để tránh tải không giới hạn; có thể gồm ACTIVE, EXPIRED, CANCELLED, REPLACED. Hiện implementation trả toàn bộ danh sách entity theo user; pagination và response DTO là việc cần hoàn thiện.

### `GET /payments/{orderCode}` và `GET /payments/history`

Xem [01-checkout-and-payos.md](./01-checkout-and-payos.md). Luôn scope theo UUID caller và không tiết lộ payment của user khác.

## 4. Scheduled expiry job

### Yêu cầu xử lý

- Dùng `@Scheduled` theo `payment.subscription.expiry-scan-delay-ms` (mặc định 60 giây); so sánh theo UTC.
- Quét tối đa 100 subscription mỗi lượt với `status = ACTIVE` và `end_date < now`; không `findAll()` toàn bảng.
- Khóa row hoặc dùng conditional update (`WHERE status='ACTIVE' AND end_date <= :now`) để đua an toàn với gia hạn/override.
- Chỉ các row thực sự chuyển `ACTIVE -> EXPIRED` mới phát event. Job có thể chạy lặp nhiều lần mà không nhân đôi event.
- Khi hết một gói, kích hoạt gói `SCHEDULED` kế tiếp nếu đã đến hạn và phát `TIER_UPGRADED` sau thay đổi DB; cập nhật cache sang Tier mới trong cùng luồng xử lý.
- Scheduler và `GET /subscriptions/me` dùng cùng quy tắc rollover, khóa user trước khi khóa subscription; transition `SCHEDULED -> ACTIVE` phải idempotent.
- Nếu user có một subscription ACTIVE mới hơn/còn hạn, không xóa cache Tier của subscription hiện tại khi expire bản ghi cũ. Cache update/invalidate phải dựa trên subscription hiện hành sau transaction.
- Khóa user và subscription, kiểm tra lại status/endDate rồi đổi `ACTIVE -> EXPIRED` trong transaction. Chỉ row thực sự đổi trạng thái mới được xóa/refresh cache và phát event sau commit.
- Kafka hiện được publish sau commit bằng `ObjectMapper`; nếu broker lỗi, lỗi được ghi log nhưng chưa có outbox/retry bền vững. Production cần transactional outbox hoặc cơ chế retry/đối soát tương đương.
- Giới hạn batch size; metrics cho scan, transitioned rows, retry/error, lag và thời gian chạy. Không log PII/secret.
- Nhiều service instance phải phối hợp bằng row locking, skip-locked/batch claim hoặc distributed scheduler lock có fencing; correctness không dựa chỉ vào lịch chạy một instance.

Hiện implementation chạy fixed-delay mặc định 60 giây, lấy batch tối đa 100, khóa user rồi khóa/recheck từng subscription trong transaction; cache refresh và event publish được đăng ký sau commit. Đã có row-level coordination, nhưng cần integration test đa worker để xác minh hành vi lock và batch khi production DB chạy đồng thời.

### Event expiration

`SUBSCRIPTION_EXPIRED` data tối thiểu:

```json
{
  "userId": "11111111-1111-4111-8111-111111111111",
  "subscriptionId": 123,
  "tierId": 4,
  "tierCode": "PRO",
  "status": "EXPIRED",
  "expiresAt": "2026-12-01T00:00:00Z"
}
```

Outer envelope theo chuẩn: `eventId`, `eventType`, UTC `timestamp`, `version: "1.0"`, `data`. Serialize bằng ObjectMapper. Consumers phải dedup theo eventId hoặc subscriptionId/state transition.

## 5. Redis tier cache

- Key: `user:{canonicalUuid}:tier`.
- JSON value: `{"tierCode":"<code>","expiresAt":<epochMillis>}`.
- TTL: `Duration.ofSeconds(3600)` (3600 giây).
- Generate JSON bằng Jackson ObjectMapper; không string concatenation.
- Cache hit không phải quyền dài hạn hơn `expiresAt`; consumers phải kiểm tra expiration hoặc cache TTL làm bounded stale window.
- Sau khi DB transaction commit:
  - Payment success/renewal: set cache theo subscription hiện active.
  - Expiry/cancel/replacement: set lại Tier active mới nếu còn hiệu lực; nếu không thì xóa key.
  - Redis outage: giữ DB truth, log warning/metric và retry/cache miss; không rollback payment đã commit.
- Cache key và payload không dùng ID số thay UUID; không cache `"PRO"` đơn thuần hoặc ngày dạng string thay epoch millis.

## 6. Kafka contracts và đồng bộ Admin

### Envelope dùng chung

```json
{
  "eventId": "<uuid-v4>",
  "eventType": "<EVENT_TYPE>",
  "timestamp": "<ISO-8601-UTC>",
  "version": "1.0",
  "data": {}
}
```

Payload luôn serialize bằng ObjectMapper. Consumer validate version/type/data; bỏ qua event type không thuộc ownership của consumer một cách có kiểm soát; malformed event gửi vào DLQ hoặc error handling policy thay vì lặp vô hạn không giám sát.

### Payment -> downstream: `subscription.events`

- `TIER_UPGRADED`: phát duy nhất sau successful verified settlement/commit.
- `SUBSCRIPTION_EXPIRED`: phát sau transaction expiry commit.
- Data chứa UUID userId, internal subscriptionId, tier ID/code/name, status, start/end/expiresAt, autoRenew và orderCode/reference nếu consumer cần đối soát. Không gửi card/bank secrets.

Payment Service hiện publish `TIER_UPGRADED` sau payment commit và `SUBSCRIPTION_EXPIRED` sau expiry commit. Cả hai event dùng envelope chuẩn và được serialize bằng `ObjectMapper`. Gửi sau commit tránh phát event cho transaction rollback nhưng không bảo đảm delivery khi Kafka lỗi; cần outbox/retry bền vững.

`TIER_UPGRADED` cũng được phát khi một subscription đã thanh toán được kích hoạt từ `SCHEDULED`; event giữ nguyên contract hiện tại để Admin Service và User Service cập nhật entitlement như một Tier active mới. Không phát Tier `SCHEDULED` như thể nó đã có hiệu lực.

### Admin -> Payment: `TIER_OVERRIDDEN`

Admin producer dùng cùng topic/event schema; Payment consumer thực hiện upsert vào payment DB:

- Validate `eventId`, `subscriptionId` (Admin subscription ID), userId UUID, updatedByAdminId UUID, tierId, status ACTIVE, start/end, autoRenew.
- Resolve Tier ID/code từ payment catalog; nếu Tier chưa đồng bộ, retry/reorder strategy hoặc DLQ rõ ràng.
- Map Admin subscription ID sang `user_subscriptions.admin_subscription_id` unique; consumer replay cập nhật cùng row, không tạo duplicate.
- Khi có subscription mới thay thế bản cũ, transition row cũ sang `REPLACED`/`EXPIRED` theo event metadata; đảm bảo chỉ một ACTIVE per user theo policy.
- Event cũ đến sau event mới không được ghi đè trạng thái/version mới. Thêm version/updatedAt hoặc sequence per aggregate để nhận biết event ordering; nếu không có, xác định strategy trước production.
- Update cache sau commit; lỗi cache không làm event bị đánh dấu thành công khi DB chưa commit.

### Admin -> Payment: `tier.events`

`TIER_CREATED`, `TIER_UPDATED`, `TIER_DEACTIVATED` là snapshot đơn Tier; consumer validate ID/code/name/price/duration/JSON và idempotently upsert theo Tier ID. Khi Admin khởi động, `TIER_CATALOG_SNAPSHOT` gửi toàn bộ catalog hiện hành; consumer upsert các Tier đó và vô hiệu hóa mềm Tier Payment-only không có trong snapshot, không xóa lịch sử. Giao dịch/consumer phải xử lý duplicate event, code collision và event ordering.

Payment-side consumers hiện upsert `TIER_OVERRIDDEN` theo `adminSubscriptionId`, khóa user trước khi thay thế subscription ACTIVE và refresh Redis sau commit. Consumer `tier.events` refresh cache các user đang dùng Tier sau khi catalog update commit. Consumers hiện chưa persist inbox/dedup theo `eventId` hoặc aggregate version; cần policy idempotency và out-of-order protection trước production.

## 7. Consistency, outbox và đối soát

- DB payment status/subscription là nguồn truth cho Payment Service.
- Outbox row được ghi cùng transaction với business mutation; producer gửi Kafka và đánh dấu published/retry. Deduplicate khi broker ack bị mất nhưng message đã publish.
- Consumer inbox/event record có unique eventId; state upsert có natural unique keys.
- Job đối soát cần phát hiện PENDING quá hạn, `SUCCESS` không có subscription, subscription ACTIVE nhưng payment chưa thành công, và cache/catalog drift.
- Không sửa amount/status thủ công không audit; manual reconciliation cần role, audit event và evidence provider.

## 8. Test bắt buộc

- Gia hạn cùng Tier có/không có gói chờ, đổi Tier khi còn hạn và bảo toàn thời gian chưa dùng, chuỗi nhiều gói `SCHEDULED`, Tier khác sau hết hạn, payment failed, duplicate payment webhook, concurrent active-subscription changes.
- Expiry job: due/not-due, nhiều batch, nhiều worker, row đổi thành active/renew trong lúc job chạy, cache update/xóa đúng current subscription, event chỉ một lần.
- Redis JSON shape + UUID key + TTL 3600, lỗi Redis không phá DB.
- `TIER_OVERRIDDEN` replay, thiếu Tier, UUID sai, previous-subscription replacement, event cũ/out-of-order.
- `tier.events` snapshot upsert/create/deactivate, JSON invalid/code conflict.
- ObjectMapper envelope schema và special characters; test bằng ObjectMapper parse, không assert chuỗi thủ công brittle.
- Mock Kafka/Redis trong unit test; test DB locking/outbox bằng H2/testcontainer theo mức độ cần thiết.
