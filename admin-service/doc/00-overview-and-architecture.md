# Bước 0: Tổng Quan & Kiến Trúc `admin-service`

## 1. Vai trò trong hệ thống LocCoc
`admin-service` (Spring Boot 3, port `8086`) là dịch vụ quản trị tập trung cho:
1. **Quản lý danh mục gói dịch vụ (`tiers`)**: Tạo, xem, cập nhật, vô hiệu hóa gói (`FREE`, `PRO`, `VIP`, ...).
2. **Quản lý & can thiệp Subscription (`user_subscriptions`)**: Xem lịch sử gói của user, nâng/gia hạn gói thủ công cho user theo UUID.
3. **Quản trị tài khoản người dùng**: Cung cấp danh sách tổng hợp cho `admin-dashboard`; trạng thái tài khoản thuộc quyền sở hữu của `auth-service`, không được cập nhật trực tiếp từ `admin_db`.
4. **Kiểm duyệt báo cáo hệ thống (`system_reports`)**: Nhận báo cáo người dùng qua route xác thực riêng ngoài `/admin/**`, sau đó Admin xử lý (`RESOLVED` / `REJECTED` kèm `BAN_USER`, `DELETE_POST`, `WARNING`, `DISMISS`).
5. **Nhật ký kiểm toán (`audit_logs`)**: Ghi vết mọi hành động của Admin kèm IP thực và payload JSON.
6. **Thống kê tổng quan (`reports/overview`, `reports/tiers-distribution`)**: Cung cấp số liệu cho `admin-dashboard`.

## 2. Kết nối hạ tầng & các service khác
- **API Gateway (`api-gateway`, `:8080`)**: Chuyển tiếp `/admin/**` $\rightarrow$ `http://localhost:8086/admin/**`, đính kèm `x-user-id` (UUID), `x-user-role`, `x-request-id`, `x-forwarded-for`, `x-real-ip`.
- **MySQL (`admin_db`, `:3307`)**: Lưu `tiers`, `user_subscriptions`, `audit_logs`, `system_reports`.
- **Redis (`:6379`)**: Cache trạng thái tier của user tại key `user:{userId}:tier` (TTL 3600s).
- **Kafka (`:9092`)**:
  - `tier.events`: Phát sự kiện đồng bộ danh mục gói (`TIER_CREATED`, `TIER_UPDATED`, `TIER_DEACTIVATED`) cho `payment-service`.
  - `subscription.events`: Phát sự kiện thay đổi gói user (`TIER_OVERRIDDEN`) cho các service tiêu thụ.
  - `admin-service` đồng thời tiêu thụ `TIER_UPGRADED` và `SUBSCRIPTION_EXPIRED` từ Payment để cập nhật read model subscription; tham chiếu Payment subscription duy nhất giúp xử lý phát lại idempotent.
  - `admin.moderation.events`: Phát sự kiện kiểm duyệt (`ADMIN_MODERATION_ACTION`) cho `post-service`, `user-service`, `notification-service`.
- **Quản lý tài khoản**: `auth-service` là nguồn dữ liệu chuẩn của account, role và account status; `user-service` sở hữu hồ sơ. Admin APIs chỉ tổng hợp qua API nội bộ/read model/event, tuyệt đối không truy vấn trực tiếp database của hai service.

## 3. Lộ trình tài liệu từng bước
1. [01-auth-and-rbac.md](file:///c:/HDV/LocCoc/admin-service/doc/01-auth-and-rbac.md) — Chuẩn hóa danh tính UUID, xác thực & phân quyền Admin (`401`/`403`) và trích xuất IP thực.
2. [02-tier-management.md](file:///c:/HDV/LocCoc/admin-service/doc/02-tier-management.md) — Quản lý gói dịch vụ, validation đầy đủ và phát event đồng bộ `tier.events`.
3. [03-user-subscription-override.md](file:///c:/HDV/LocCoc/admin-service/doc/03-user-subscription-override.md) — Can thiệp gói user theo UUID, xử lý nâng/gia hạn chuẩn xác, cache Redis TTL & Kafka envelope.
4. [04-reports-and-audit-logs.md](file:///c:/HDV/LocCoc/admin-service/doc/04-reports-and-audit-logs.md) — Xử lý báo cáo vi phạm có kiểm tra chuyển trạng thái và ghi Audit Log an toàn JSON.
5. [05-analytics-and-health.md](file:///c:/HDV/LocCoc/admin-service/doc/05-analytics-and-health.md) — Tối ưu query thống kê tổng quan (tránh `findAll()`) và bổ sung Health Check + migration SQL.
6. [06-user-management.md](file:///c:/HDV/LocCoc/admin-service/doc/06-user-management.md) — Hợp đồng danh sách user cho dashboard và khóa/mở khóa account qua `auth-service`.
