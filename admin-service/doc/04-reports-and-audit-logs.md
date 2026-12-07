# Bước 4: Quản Lý Báo Cáo Vi Phạm & Nhật Ký Kiểm Toán (Reports & Audit Logs)

## 1. Báo cáo hệ thống

### User gửi báo cáo

| Method | Path | Mô tả |
| :--- | :--- | :--- |
| `POST` | `/reports` | User đã xác thực gửi báo cáo; route nằm ngoài `/admin/**` |

- Chỉ yêu cầu danh tính user đã xác thực; không yêu cầu role Admin. Gateway vẫn phải xác thực Bearer token và inject `x-user-id` UUID đáng tin cậy.
- `reporterId` được lấy từ principal/header đã xác thực, **không nhận từ request body**. User không được giả mạo reporter khác.
- Body gồm `targetType` (`USER`, `POST`, `COMMENT`, `CHAT`), `targetId`, `reason`, `description`; validate bắt buộc và giới hạn độ dài theo DTO/schema.
- Tạo report ở trạng thái `PENDING`; không cho user gọi route resolve hoặc các API quản trị.
- Route tạo report user không được đặt dưới `/admin/**`, vì interceptor của prefix này chỉ dành cho Admin.
- Thành công trả HTTP `201` với envelope `ApiResponse` (body `statusCode` vẫn `200` theo convention hiện tại); validation trả `400`, thiếu/sai xác thực `401`.

> **OpenAPI drift cần xử lý ở bước triển khai:** `openapi.yaml` hiện còn mô tả `POST /admin/reports` và body có `reporterId`. Khi triển khai, chuyển contract đó sang `POST /reports`, bỏ `reporterId` khỏi body và lấy identity từ principal; giữ các endpoint quản trị ở `/admin/reports`.

### API quản trị (`/admin/reports`)

| Method | Path | Mô tả |
| :--- | :--- | :--- |
| `GET` | `/admin/reports` | Danh sách báo cáo (phân trang, lọc theo `status`, `targetType`) |
| `GET` | `/admin/reports/{id}` | Chi tiết báo cáo |
| `PUT` | `/admin/reports/{id}/resolve` | Xử lý báo cáo (`RESOLVED` / `REJECTED`) |

### Quy tắc xử lý `SystemReport`
- `reporterId`, `targetId`, `resolvedByAdminId` lưu dạng `String` (hỗ trợ UUID).
- `targetType` chuẩn hóa UPPERCASE và validate thuộc tập `USER`, `POST`, `COMMENT`, `CHAT`.
- `resolveReport`:
  - Kiểm tra báo cáo đang ở trạng thái `PENDING`. Nếu đã `RESOLVED` hoặc `REJECTED` trước đó $\rightarrow$ trả về `409 Conflict` / `400 Bad Request`, không cho xử lý đè lần 2.
  - Validate `status` thuộc `{RESOLVED, REJECTED}` và `actionTaken` thuộc `{BAN_USER, DELETE_POST, DISMISS, WARNING}`.
  - Ghi `audit_logs` bằng `ObjectMapper`: chỉ gán `targetUserId = saved.getTargetId()` khi `targetType == "USER"`, còn lại `targetUserId = null` (vẫn lưu đủ `targetType` và `targetId` trong `detailsJson`).
  - Bắn Kafka event lên `admin.moderation.events` theo event envelope chuẩn.

## 2. Nhật ký kiểm toán (`/admin/audit-logs`)
| Method | Path | Mô tả |
| :--- | :--- | :--- |
| `GET` | `/admin/audit-logs` | Toàn bộ audit log (phân trang, sắp xếp mới nhất trước, hỗ trợ lọc tùy chọn `action`) |
| `GET` | `/admin/audit-logs/user/{targetUserId}` | Lọc log theo `targetUserId` (UUID) |
| `GET` | `/admin/audit-logs/admin/{adminId}` | Lọc log theo `adminId` (UUID) |

- Đảm bảo mọi giá trị `detailsJson` ghi xuống MySQL đều là JSON hợp lệ sinh từ `ObjectMapper`.
- ID user/admin trong `reporterId`, `targetId` khi target là USER, `resolvedByAdminId` và `audit_logs` luôn là UUID dạng `String`; `targetId` của POST/COMMENT/CHAT là ID chuỗi của đối tượng tương ứng.
