# 00 — Kiến trúc và bảo mật Payment Service

## 1. Mục đích và phạm vi

Payment Service chịu trách nhiệm tạo payment link PayOS, xác minh kết quả thanh toán, lưu transaction/subscription trong `payment_db`, cung cấp trạng thái cho user và đồng bộ dữ liệu qua Kafka. Dịch vụ không quản lý account, role hoặc thông tin profile.

Tài liệu này là mục tiêu kiến trúc cho implementation kế tiếp. Các endpoint/behavior được gắn nhãn **Hiện trạng** là điều đã quan sát trong mã nguồn; phần còn lại là **Yêu cầu đích**, không hàm ý đã được triển khai.

## 2. Cấu trúc và trách nhiệm

```text
Client
  -> API Gateway (Bearer authentication, UUID identity, role/rate-limit)
      -> Payment Controller
          -> Payment/Subscription Service
              -> payment_db repositories
              -> PayOS SDK 2.x (checkout / webhook verification)
              -> Redis (subscription-tier read cache)
              -> Kafka (subscription.events)

admin-service --tier.events--------------------> Payment Tier Catalog Consumer
admin-service --subscription.events------------> Payment Admin Override Consumer
payment-service --subscription.events----------> downstream projections
```

- Controller: HTTP contract, validation, identity/header boundary.
- Service: checkout/payment state machine, subscription lifecycle, transaction boundary and external side effects.
- Repository: ownership-scoped reads, pessimistic row locking, constraints and batch expiry query.
- Consumer: validate and idempotently project trusted Admin events into payment-owned tables.
- Scheduled job: expire due subscriptions in bounded batches.
- PayOS SDK: verify callbacks and call provider operations; secrets remain server-side.

## 3. Database ownership and schema

`payment_db` is owned by Payment Service. Its current schema includes:

- `tiers`: local catalog copy synchronized from Admin `tier.events`.
- `payment_transactions`: provider order, user UUID, tier, amount, reference and payment status.
- `payment_checkout_attempts`: maps each `(user_id, idempotency_key)` to its order, including new keys that reuse the same open checkout.
- `payment_checkout_user_locks`: per-user checkout serialization; separate from `subscription_user_locks` to avoid lock-order conflicts with settlement.
- `user_subscriptions`: payment-owned user subscription plus optional `admin_subscription_id` for Admin override synchronization.

All cross-service account identifiers (`user_id`, `updated_by_admin_id`) must be `VARCHAR(36)` and Java `String` canonical UUID. Internal row IDs (`id`, `tier_id`, `admin_subscription_id`) and numeric PayOS `order_code` remain separate domain identifiers. Do not convert tier/subscription/order IDs to UUID, and never default a user ID to `"1"`.

Use schema migrations for new constraints, idempotency records, webhook/outbox records and indexes. Production startup must not silently mutate schema with `ddl-auto=update`; use migration-managed DDL and Hibernate validation. Do not add foreign keys to tables owned by Auth/Admin.

### Constraints and indexes to establish

- Unique `payment_transactions.order_code`.
- Unique `(user_id, idempotency_key)` for checkout replay protection, where the request idempotency key is stored.
- Index `(user_id, created_at)` for payment history and `(user_id, status, created_at)` for subscription selection.
- Unique `user_subscriptions.admin_subscription_id` when non-null.
- Index `(status, end_date)` for expiry batches.
- Optional unique provider reference if PayOS guarantees the reference uniqueness in the service scope; verify provider guarantees before enforcing.
- Unique outbox event ID and consumer inbox/event ID if outbox/inbox tables are introduced.

## 4. Trust boundaries and identity

- External client authenticates through API Gateway. Gateway removes client-supplied `x-user-id` and injects the authenticated canonical UUID.
- Payment Service validates UUID syntax and normalizes it before using it in a query, cache key, or event.
- `/payments/create-checkout`, `/payments/{orderCode}`, `/payments/history`, `/subscriptions/me`, `/subscriptions/history`, and `/subscriptions/tiers` require authenticated user context at Gateway.
- Ownership is enforced again in the service/repository: a valid UUID does not authorize access to another user's transaction.
- `POST /payments/webhook/payos` is public and bypasses user Bearer auth; PayOS HMAC verification is mandatory before mutation.
- `POST /payments/webhook/confirm` is privileged merchant configuration. Gateway must require an Admin role. Direct service access is private-network-only; configure a trusted internal credential if direct callers are possible.
- Do not use database access or `x-user-role` from an untrusted public caller to infer authorization.

## 5. Configuration and secret handling

External configuration keys include `PAYMENT_DB_URL`, `PAYMENT_DB_USER`, `PAYMENT_DB_PASSWORD`, `REDIS_HOST`, `REDIS_PORT`, `KAFKA_BOOTSTRAP_SERVERS`, `PAYOS_CLIENT_ID`, `PAYOS_API_KEY`, `PAYOS_CHECKSUM_KEY`, `PAYOS_RETURN_URL`, and `PAYOS_CANCEL_URL`.

- Production secrets come from deployment secret storage/environment, never from committed `.env`.
- `.env.example` contains placeholders only. Remove unsafe dummy credential defaults in production profiles; fail startup/readiness clearly if required production credentials are absent.
- Do not print credential values, prefixes, lengths, checksum values, raw signature, bearer token or full webhook body.
- Validate callback URL scheme/host against approved deployment configuration. Do not accept client-supplied return/cancel URLs for checkout.
- Configure HTTP timeouts/retries intentionally. Do not automatically retry non-idempotent PayOS create-link calls without an idempotency strategy.
- Do not overwrite preexisting environment configuration while loading local `.env`.

## 6. PayOS and event security

- Use PayOS Java SDK 2.x for payment link creation and HMAC verification.
- Amount, currency, Tier status and user identity are server-derived. A callback is not authoritative until signature and stored transaction checks pass.
- Kafka consumer input is untrusted at the serialization boundary even on an internal topic: parse with `ObjectMapper`, validate envelope/version/event/data, UUIDs, IDs, allowed statuses and timestamp fields before writing.
- Serialize events with `ObjectMapper`; never build JSON using concatenation or `String.format`.
- Kafka envelope: `eventId` UUID, `eventType`, UTC ISO-8601 `timestamp`, `version`, and typed `data`.
- Consumer processing must tolerate redelivery, restart and out-of-order events. Use event ID inbox/deduplication where needed and natural unique keys for upserts.

## 7. Failure and observability policy

Use safe, structured logs with correlation/request ID, order code, event ID/type and state transition. Never log payment secrets or sensitive bank data.

- Invalid UUID/request: HTTP 400.
- Unauthenticated user: HTTP 401; missing Admin role: HTTP 403 (normally enforced by Gateway).
- Order does not belong to caller: follow non-disclosure policy and return 404 (or documented 403 consistently).
- Invalid PayOS signature/malformed provider payload: HTTP 400, no side effects.
- Verified webhook amount mismatch or impossible state transition: reject as non-retryable business anomaly (documented 4xx) and alert/reconcile.
- Temporary DB, Redis/Kafka availability or internal failure: preserve retry/recovery semantics. DB failure during webhook must surface as HTTP 500 so PayOS can retry.
- Do not convert a failed DB/Kafka operation into an HTTP 200 “success” response.
- Avoid returning raw exception messages for unexpected server errors.

## 8. Implementation status and remaining gaps

The current implementation includes:

- UUID identity validation, ownership-scoped payment queries and Admin-role checking for webhook URL confirmation.
- Checkout rejection for inactive or non-positive-price Tiers and exact integer-VND amount conversion.
- Persistent MySQL auto-increment order-code reservations seeded above historical orders, plus a unique payment order-code constraint.
- User-scoped checkout idempotency and separate committed writes for PENDING, checkout-link and FAILED states.
- Verified webhook handling with a pessimistic payment-row lock, exact amount comparison, terminal `FAILED`/`CANCELLED` states and propagated processing errors.
- `GET /subscriptions/tiers`, ownership-scoped `GET /payments/{orderCode}`, paginated `GET /payments/history`, subscription cycle history and a bounded expiry scheduler.
- Redis tier JSON with one-hour TTL and Kafka JSON envelopes serialized through `ObjectMapper`; consumers project Admin Tier/override events into `payment_db`.

Remaining production-hardening items:

1. Add transactional outbox/inbox or equivalent durable publish/retry and event deduplication. Current Kafka sends are direct or after-commit; a broker failure after DB commit can lose an event, and consumer event ordering/versioning needs an explicit policy.
2. Paginate `GET /subscriptions/history` and return a response DTO rather than JPA entities. Define behavior for `/subscriptions/me` when the newest ACTIVE row has expired while older ACTIVE rows exist.
3. Add database-backed integration tests for concurrent order allocation, webhook pessimistic locking, expiry workers and event consumer replay/out-of-order behavior; current unit tests alone do not prove MySQL multi-instance locking.
4. Provide migration/upgrade steps for existing databases and confirm production profiles require real PayOS credentials, disable SQL logging and avoid Hibernate schema mutation.
5. Narrow PayOS SDK verification exception handling if the SDK can throw transient/internal errors that should not be classified as HTTP 400.

## 9. Acceptance criteria

- Cross-service IDs are UUID strings end-to-end; no numeric identity fallback.
- Every payment mutation is protected by transaction/lock/unique constraints and can safely replay.
- No paid entitlement is granted from an unverified, wrong-amount or failed payment.
- Temporary provider/database errors preserve recoverability and do not leave a success-shaped response.
- User endpoints enforce row ownership; privileged webhook confirmation enforces Admin RBAC.
- Redis and Kafka payloads have stable JSON contracts and are covered by tests.
- OpenAPI, migrations, rulebook, docs and tests agree before code is released.
