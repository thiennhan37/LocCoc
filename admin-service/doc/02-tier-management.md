# Bước 2: Quản Lý Gói Dịch Vụ (Tier Catalog Management)

## 1. Chức năng & Endpoints
Base path: `/admin/tiers` (yêu cầu quyền Admin).

| Method | Path | Mô tả |
| :--- | :--- | :--- |
| `GET` | `/admin/tiers` | Lấy danh sách tất cả gói (hỗ trợ lọc tùy chọn `?activeOnly=true\|false`) |
| `GET` | `/admin/tiers/{id}` | Chi tiết 1 gói theo `id` |
| `POST` | `/admin/tiers` | Tạo gói dịch vụ mới |
| `PUT` | `/admin/tiers/{id}` | Cập nhật thông tin gói, giá, hạn mức, tính năng, trạng thái |
| `DELETE` | `/admin/tiers/{id}` | Vô hiệu hóa gói (soft delete: đặt `isActive = false`) |

## 2. Quy tắc nghiệp vụ & Validation
1. **Chuẩn hóa mã gói (`code`):**
   - `CreateTierRequest.code` chỉ cho phép `[A-Za-z0-9_-]{2,50}`, chuyển thành `UPPERCASE` và `trim()` **trước khi** kiểm tra `existsByCodeIgnoreCase` / `existsByCode`. Nếu đã tồn tại $\rightarrow$ `409 Conflict` hoặc `400 Bad Request` (`DuplicateResourceException` / `IllegalArgumentException`).
2. **Validate giá trị:**
   - `CreateTierRequest` và `UpdateTierRequest` đều phải gắn `@Valid`.
   - `price >= 0` (`@DecimalMin("0.0")`), `durationDays >= 1` (`@Min(1)`).
   - Nếu `limitsJson` hoặc `featuresJson` được gửi lên (không null/blank), kiểm tra phải là JSON hợp lệ bằng `ObjectMapper.readTree(...)` trước khi lưu xuống MySQL cột `JSON`.
3. **Audit Log & Event Sync:**
   - Tạo/cập nhật/vô hiệu hóa Tier ghi vào `audit_logs` (`CREATE_TIER`, `UPDATE_TIER`, `DEACTIVATE_TIER`) bằng `ObjectMapper` để sinh `detailsJson` hợp lệ.
   - Bắn Kafka event lên topic `tier.events` với event envelope chuẩn (`TIER_CREATED`, `TIER_UPDATED`, `TIER_DEACTIVATED`) chứa toàn bộ snapshot của `Tier` (`id`, `code`, `name`, `description`, `price`, `durationDays`, `limitsJson`, `featuresJson`, `isActive`) để `payment-service` đồng bộ sang `payment_db`.
   - Xóa cache danh sách gói `tiers:catalog` trên Redis (nếu có).
   - Khi `admin-service` khởi động, phát một snapshot đầy đủ của catalog qua transactional outbox. `payment-service` cập nhật các Tier hiện có và vô hiệu hóa mềm các Tier chỉ còn trong `payment_db`, giữ nguyên lịch sử giao dịch. Cần để `payment-service` và Kafka chạy để consumer nhận snapshot.
