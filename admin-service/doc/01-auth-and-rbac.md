# Bước 1: Danh Tính UUID, Xác Thực & Phân Quyền (Auth & RBAC)

## 1. Invariants danh tính và ranh giới truy cập
- Mọi ID định danh **user/admin** dùng UUID dạng `String` ở API, DTO, entity, audit, event và cache. Cột ID nội bộ như `tierId`, `subscriptionId`, `reportId` vẫn có thể là `Long`; không được nhầm ID nghiệp vụ với account UUID.
- Không có `defaultValue = "1"` cho `x-user-id`; không tin ID/role do client tự gửi nếu không được Gateway xác thực và ghi đè.
- Mọi endpoint `/admin/**` phải yêu cầu UUID hợp lệ và role Admin. User thường không được phép truy cập; gọi thẳng service cũng không được bypass interceptor/RBAC.
- `POST /reports` là route dành cho user đã đăng nhập và nằm ngoài `/admin/**`; route này không được mở công khai vô danh. `reporterId` phải lấy từ danh tính xác thực đáng tin cậy, không tin `reporterId` trong body.
- Account, role và trạng thái khóa thuộc sở hữu `auth-service`; profile thuộc `user-service`. `admin-service` không truy cập trực tiếp database của hai service.

## 2. Thiết kế chuẩn
### 2.1. Thành phần `AdminAuthInterceptor` + `AdminRequestContext`
Áp dụng cho toàn bộ đường dẫn `/admin/**` (trừ `/` và `/health`):
1. **Kiểm tra Internal Gateway Secret (tùy chọn theo cấu hình):**
   - Nếu `admin.security.internal-gateway-secret` được cấu hình (khác rỗng), kiểm tra header `x-internal-gateway-secret` phải trùng khớp (constant-time compare). Nếu không khớp $\rightarrow$ `401 Unauthorized`.
2. **Xác thực `x-user-id`:**
   - Bắt buộc có header `x-user-id` và parse thành công bằng `UUID.fromString(...)`.
   - Thiếu hoặc sai định dạng UUID $\rightarrow$ ném `UnauthorizedException` (`401`).
   - Lưu chuẩn hóa `uuid.toString().toLowerCase()`.
3. **Kiểm tra vai trò Admin (`x-user-role` / `x-user-roles`):**
   - Đọc header `x-user-role` (hoặc `x-user-roles`, tách theo dấu `,`).
   - Cho phép nếu có role (không phân biệt hoa/thường) là `admin`, `role_admin`, hoặc `super_admin`.
   - Thiếu role hoặc role khác (vd `user`, `moderator`) $\rightarrow$ ném `ForbiddenException` (`403`).
4. **Trích xuất Client IP:**
   - Ưu tiên `x-real-ip` (nếu hợp lệ, không blank) $\rightarrow$ địa chỉ đầu tiên trong `x-forwarded-for` $\rightarrow$ `request.getRemoteAddr()`.
5. **Lưu ngữ cảnh vào Request Attribute:**
   - Lưu `AdminPrincipal(adminId, role, clientIp)` vào `HttpServletRequest` attribute để Controller dùng, xóa bỏ hoàn toàn `@RequestHeader(..., defaultValue = "1")` lặp lại ở từng method.

Các quy tắc trên áp dụng cho mọi thao tác quản trị người dùng; chi tiết danh sách dashboard và khóa/mở khóa account nằm trong [06-user-management.md](./06-user-management.md).

## 3. Quy chuẩn Exception & Response
- `UnauthorizedException` $\rightarrow$ HTTP `401`, body `ApiResponse.error(401, ...)`.
- `ForbiddenException` $\rightarrow$ HTTP `403`, body `ApiResponse.error(403, ...)`.
- `IllegalArgumentException` / Validation / JSON parse error / Type mismatch $\rightarrow$ HTTP `400`.
- `ResourceNotFoundException` $\rightarrow$ HTTP `404`.
- Lỗi không xác định (`Exception`) $\rightarrow$ HTTP `500`, không lộ `ex.getMessage()` nội bộ ra response.
