# Admin and Payment production rollout

Before starting either Spring service with `SPRING_PROFILES_ACTIVE=prod`:

1. Configure `ADMIN_DB_URL`, `ADMIN_DB_USER`, `ADMIN_DB_PASSWORD`, `PAYMENT_DB_URL`, `PAYMENT_DB_USER`, and `PAYMENT_DB_PASSWORD`.
2. Configure `PAYOS_CLIENT_ID`, `PAYOS_API_KEY`, and `PAYOS_CHECKSUM_KEY` for payment-service.
3. Generate separate random values of at least 32 characters for `ADMIN_INTERNAL_GATEWAY_SECRET` and `PAYMENT_INTERNAL_GATEWAY_SECRET`. Set each value in both its service and the API Gateway environment. Production Gateway startup rejects missing or short values.
4. Configure `REDIS_HOST` and `KAFKA_BOOTSTRAP_SERVERS`.
5. Apply `admin-service/src/main/resources/db/migration-outbox-v1.sql` to `admin_db` and `payment-service/src/main/resources/db/migration-outbox-v1.sql` to `payment_db` before startup. Production Hibernate uses `ddl-auto: validate` and will not create these tables.

The gateway attaches the service-specific secret to proxied requests. Payment-service excludes only `/payments/webhook/payos` from the internal-secret check because PayOS authenticates that callback with its signature; all other payment and subscription routes require the gateway secret.

Outbox delivery is at-least-once. Events keep a stable `eventId` across retries, so consumers should deduplicate by that ID.
