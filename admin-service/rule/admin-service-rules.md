# Quy Chuẩn Phát Triển Cho AI — `admin-service`

Tài liệu này là bộ quy tắc bắt buộc khi AI đọc, sửa đổi hoặc mở rộng mã nguồn trong `admin-service` (port `8086`, Spring Boot 3 + MySQL `admin_db` + Redis + Kafka).

---

## 1. Kiến Trúc & Ranh Giới Dịch Vụ (Service Boundaries)
- **Layered Architecture:** `controller` $\rightarrow$ `service` $\rightarrow$ `repository` / `entity` / `dto`.
  - `controller`: Chỉ nhận request, kiểm tra `@Valid`, lấy `AdminContext` (từ request attribute/header đã xác thực), gọi `service` và bọc kết quả bằng `ApiResponse<T>`. Tuyệt đối không viết business logic hay truy cập repository trực tiếp.
  - `service`: Chứa toàn bộ logic nghiệp vụ, `@Transactional`, ghi `AuditLog`, cập nhật Redis và bắn Kafka event.
  - `repository`: Truy vấn JPA, ưu tiên query tổng hợp (`COUNT`, `GROUP BY`, `SUM`) thay vì `findAll()` rồi xử lý trên RAM.
- **Database-per-Service:** `admin-service` chỉ sở hữu schema `admin_db` (`tiers`, `user_subscriptions`, `audit_logs`, `system_reports`). Không truy cập trực tiếp database `accounts`, `users`, hay `payment_db`.
- **Quản trị account:** `auth-service` sở hữu account, role và account status; `user-service` sở hữu profile. User list của Admin phải tổng hợp qua API nội bộ/read model/event, không query trực tiếp database service khác. Khóa/mở khóa phải đi qua API có RBAC của `auth-service`.
- **Không tự ý sửa secrets / `.env`:** Mọi cấu hình nhạy cảm đọc từ environment / `application.yml`, không ghi đè System Properties bất chấp biến môi trường đã truyền sẵn.

---

## 2. Hợp Đồng Danh Tính & Phân Quyền (Identity & RBAC Rules)
1. **UUID Identity:**
   - `x-user-id` do `api-gateway` truyền xuống là **UUID string** (36 ký tự, khớp với `auth-service` và `user-service`).
   - Toàn bộ định danh user/admin (`adminId`, `userId`, `targetUserId` khi target là USER, `reporterId`, `resolvedByAdminId`, `updatedByAdminId`) trong API/DTO/entity/audit/event/cache và cột schema **bắt buộc là UUID dạng `String`/`VARCHAR(36)`**; không dùng `Long`/`BIGINT` và không đặt `defaultValue = "1"`.
   - ID nội bộ của domain như `tierId`, `subscriptionId`, `reportId`, `auditLogId` có thể là `Long`/`BIGINT`; không chuyển nhầm ID nghiệp vụ sang UUID.
2. **Bảo vệ Endpoint `/admin/**`:**
   - Mọi request tới `/admin/**` bắt buộc đi qua lớp kiểm tra quyền (`AdminAuthInterceptor` / Filter):
     - Thiếu `x-user-id` hoặc `x-user-id` không đúng định dạng UUID $\rightarrow$ trả về **`401 Unauthorized`**.
     - `x-user-role` (hoặc `x-user-roles`) không chứa quyền `admin` / `ROLE_ADMIN` / `super_admin` (so sánh không phân biệt hoa thường) $\rightarrow$ trả về **`403 Forbidden`**.
     - Nếu cấu hình `ADMIN_INTERNAL_GATEWAY_SECRET` được bật (khác rỗng), bắt buộc khớp header `x-internal-gateway-secret`, nếu sai trả về `401`.
   - Các endpoint health check (`/`, `/health`) nằm ngoài `/admin/**` được phép truy cập công khai.
3. **Truy vết IP thực (Client IP):**
   - Lấy IP theo thứ tự ưu tiên: `x-real-ip` $\rightarrow$ phần tử đầu của `x-forwarded-for` $\rightarrow$ `request.getRemoteAddr()`.

---

## 3. Quy Chuẩn Dữ Liệu, JSON, Redis & Kafka
1. **Validation & DTO:**
   - Mọi Request DTO (kể cả `PUT` update) phải gắn `@Valid` ở Controller và có Jakarta Validation annotation (`@NotBlank`, `@NotNull`, `@DecimalMin`, `@Min`, `@Pattern`...).
   - Không trả lỗi nội bộ raw (`ex.getMessage()`) ở HTTP 500 ra client trong `GlobalExceptionHandler`; chỉ log stacktrace phía server và trả thông báo an toàn.
   - Bắt riêng lỗi `MissingRequestHeaderException`, `MethodArgumentTypeMismatchException`, `HttpMessageNotReadableException`, `NoResourceFoundException` để trả đúng `400`/`404` thay vì rơi vào `500`.
2. **JSON Serialization (An toàn MySQL `JSON` column):**
   - **Cấm** dùng `String.format(...)` để tự ghép chuỗi JSON cho `audit_logs.details_json` hoặc Kafka payload (dễ lỗi cú pháp JSON khi user input chứa `"`, `\`, xuống dòng).
   - **Bắt buộc** dùng Jackson `ObjectMapper` để validate JSON đầu vào và serialize mọi `Map` / DTO thành JSON string trước khi ghi JSON column hoặc phát Kafka payload; cấm nối chuỗi JSON thủ công.
3. **Redis Strategy:**
   - Key tier của user: `user:{userId}:tier`.
   - Giá trị phải là JSON chuẩn `{"tierCode":"PRO","expiresAt":<epochMillis>}` kèm **TTL = 3600 giây (1 giờ)** theo `architecture-rules.md`.
   - `userId` trong key phải là UUID dạng chuẩn; không cache value dạng chuỗi rời như `"PRO"` hoặc ép thời hạn thành chuỗi ngày.
   - Khi cập nhật hoặc vô hiệu hóa tier, xóa hoặc cập nhật cache tương ứng; lỗi Redis chỉ log warning, không làm rollback giao dịch DB chính trừ khi có yêu cầu đặc biệt.
4. **Kafka Event Envelope:**
   - Mọi sự kiện bắn lên Kafka (`subscription.events`, `tier.events`, `admin.moderation.events`) phải theo cấu trúc chuẩn:
     ```json
     {
       "eventId": "<uuid-v4>",
       "eventType": "<EVENT_TYPE>",
       "timestamp": "<ISO-8601-UTC>",
       "version": "1.0",
       "data": { ... }
     }
     ```
   - Khi tạo/sửa/vô hiệu hóa Tier trên `admin_db`, bắn event lên topic `tier.events` (`TIER_CREATED`, `TIER_UPDATED`, `TIER_DEACTIVATED`) để `payment-service` có thể đồng bộ bất đồng bộ.
   - Báo cáo do user tạo phải qua `POST /reports` đã xác thực (ngoài `/admin/**`); không dùng `POST /admin/reports` cho user thường và không tin `reporterId` từ body.

---

## 4. Audit Logging Bắt Buộc
- Mọi thao tác thay đổi trạng thái hệ thống (`CREATE_TIER`, `UPDATE_TIER`, `DEACTIVATE_TIER`, `OVERRIDE_USER_TIER`, `RESOLVE_REPORT`) **bắt buộc** ghi vào bảng `audit_logs` trong cùng transaction DB.
- Lưu đầy đủ: `adminId` (UUID), `action`, `targetUserId` (chỉ gán khi đối tượng là USER, không gán nhầm ID của POST/COMMENT/CHAT vào `targetUserId`), `detailsJson` (JSON hợp lệ), `ipAddress`.

---

## 5. Quy Chuẩn Build & Kiểm Thử (Testing Rules)
- `pom.xml` phải cấu hình `maven-compiler-plugin` với `annotationProcessorPaths` cho Lombok để build ổn định trên mọi JDK (JDK 17–24).
- Sử dụng H2 (`MODE=MySQL`, scope `test`) để chạy kiểm thử độc lập không phụ thuộc MySQL ngoài.
- **Bắt buộc viết Unit Test bằng JUnit 5 + Mockito cho mọi thay đổi nghiệp vụ**: mock repository, gateway/service client, Kafka, Redis và kiểm tra kết quả cùng side effects; không phụ thuộc MySQL/Redis/Kafka chạy ngoài.
- Endpoint/controller hoặc request validation thay đổi phải có MockMvc Controller Test để kiểm tra status code, `ApiResponse` payload, validation và auth boundary.
- Các test tối thiểu cần bao phủ:
  - Phân quyền `401` / `403` cho `/admin/**`.
  - Validate UUID và DTO (`400`).
  - Duplicate code (`409`), not found (`404`), JSON input sai và serialization an toàn khi input có ký tự đặc biệt.
  - Logic nâng/gia hạn Tier, cache key/value/TTL 3600s, Kafka event envelope, audit log và chuyển trạng thái Report.
- Không kết thúc task khi chỉ compile thành công; chạy targeted tests cho logic vừa đổi và báo rõ test nào chưa thể chạy.
