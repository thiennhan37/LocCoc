# Bước 6: Quản Trị Tài Khoản Người Dùng (Admin User Management)

Tài liệu này đặc tả các hợp đồng cần có cho `admin-dashboard`. Đây là yêu cầu API, không khẳng định các endpoint đã được triển khai. `openapi.yaml` hiện chưa mô tả `GET /admin/users`; cần đồng bộ OpenAPI khi triển khai.

## 1. Ranh giới sở hữu dữ liệu

- `auth-service` là nguồn dữ liệu chuẩn cho account, UUID, email/phone, role, account status và xác thực. `user-service` sở hữu hồ sơ như tên hiển thị, username, avatar và dữ liệu xã hội.
- `admin-service` có thể cung cấp API tổng hợp cho dashboard qua API nội bộ có xác thực, read model hoặc event; **không** đọc trực tiếp database `accounts`/`users` và không sở hữu bản sao có thể ghi của account status.
- `tier` lấy từ subscription/admin read model; số liệu bạn bè, moments, widgets, chi tiêu và hoạt động gần nhất phải được lấy từ service sở hữu dữ liệu. Trường chưa có nguồn dữ liệu trả `null` và dashboard hiển thị trạng thái chưa có dữ liệu, không tự dựng số liệu.
- Mọi `userId`/`adminId` trên request, response, event, audit log và persistence đều là UUID dạng chuỗi. ID nội bộ như `tierId` vẫn có thể là số.

## 2. Danh sách người dùng cho dashboard

| Method | Path | Quyền | Mô tả |
| :--- | :--- | :--- | :--- |
| `GET` | `/admin/users` | Admin | Trả danh sách tổng hợp có phân trang và bộ lọc |

Query parameters:

| Tên | Kiểu | Mô tả |
| :--- | :--- | :--- |
| `page` | integer, mặc định `0` | Trang bắt đầu từ 0 |
| `size` | integer, mặc định `20`, tối đa `100` | Số bản ghi mỗi trang |
| `search` | string | Tìm không phân biệt hoa thường theo email, username hoặc tên hiển thị |
| `role` | string | Lọc theo role account chuẩn |
| `status` | string | Lọc theo trạng thái hiển thị ở dưới |
| `tierCode` | string | Lọc theo gói subscription hiện tại |

Response `200` dùng envelope `ApiResponse` chuẩn; `data` chứa Spring `Page<UserAdminResponse>` (`content`, `pageable`, `totalElements`, `totalPages`, `number`, `size`, v.v.). Ví dụ cấu trúc mỗi phần tử:

```json
{
  "id": "e91d514d-620c-44d0-9080-69d2e8cc5501",
  "email": "user@example.com",
  "fullName": "Nguyen Van A",
  "username": "nguyenvana",
  "phoneNumber": null,
  "role": "USER",
  "status": "ACTIVE",
  "currentTierCode": "FREE",
  "currentTierName": "Free",
  "friendsCount": null,
  "momentsCount": null,
  "widgetsCount": null,
  "totalSpent": null,
  "createdAt": "2026-12-01T10:00:00Z",
  "lastActiveAt": null,
  "avatarUrl": null
}
```

- `id` luôn là UUID. Không trả `passwordHash`, access/refresh token, secret hoặc thông tin xác thực.
- Role lấy từ account authority (`USER`, `MODERATOR`, `ADMIN`); nhãn hiển thị/creator nếu có không được dùng làm quyền RBAC.
- Trạng thái chuẩn cho dashboard: `ACTIVE`, `BANNED`, `PENDING_VERIFICATION`, `INACTIVE`. Map lần lượt từ Auth `active`, `suspended`, `pending_verification`, và account đã soft-delete. Không cho phép filter/query làm lộ credential hoặc account đã xóa ngoài chính sách quản trị.
- `GET /admin/users` phải qua Admin interceptor/RBAC như mọi `/admin/**`: thiếu/sai identity `401`, thiếu role Admin `403`; query không hợp lệ `400`. Kết quả thành công dùng HTTP `200`.
- `admin-dashboard` phải unwrap `ApiResponse.data.content` và xử lý pagination thay vì giả định body luôn là raw array. Các metric nullable phải được hiển thị là chưa có dữ liệu.

## 3. Khóa/mở khóa account

Auth đã có API cập nhật trạng thái account; dashboard gọi qua API Gateway với Bearer token admin:

| Hành động trên dashboard | Method & path | Request body |
| :--- | :--- | :--- |
| Khóa (Ban) | `PATCH /auth/accounts/{userId}/status` | `{"status":"suspended"}` |
| Mở khóa (Unban) | `PATCH /auth/accounts/{userId}/status` | `{"status":"active"}` |

- `{userId}` bắt buộc là UUID. API Auth hiện yêu cầu role `admin`, xác minh Bearer/session, và trả account snapshot; không gửi `BANNED` trực tiếp đến Auth.
- Map trạng thái UI `BANNED` sang Auth `suspended`; map `ACTIVE` sang Auth `active`. Không thể dùng API này để chuyển sang `pending_verification` hoặc xóa account.
- Server phải từ chối tự khóa chính admin đang đăng nhập (`403`) và không cho khóa account có role `ADMIN` từ giao diện/luồng Admin thông thường; không chỉ dựa vào nút disabled phía client.
- Sai status/UUID trả `400`; không có account hoặc account không thể chuyển trạng thái theo chính sách trả `404`; không đủ quyền hoặc vi phạm chính sách bảo vệ admin trả `403`. Lặp lại cùng trạng thái không tạo lần chuyển trạng thái mới.
- Chỉ sau khi Auth xác nhận thay đổi thành công mới ghi audit: `BAN_USER` hoặc `UNBAN_USER`, `adminId`, `targetUserId`, trạng thái trước/sau, lý do (nếu có) và client IP. Không ghi credential hay token. Auth là nguồn chuẩn của status; không sửa account trực tiếp trong `admin_db`.

## 4. Rà soát hợp đồng trước triển khai

- Bổ sung `GET /admin/users` và schema `UserAdminResponse` vào `openapi.yaml`, bao gồm query, pagination, status code và envelope.
- Dashboard hiện có mock `getUsers`/`updateUserStatus`; khi bật API thật, đổi sang unwrap envelope/pagination và gọi Auth endpoint status qua Gateway.
- Bảo đảm Gateway chỉ inject identity headers từ token đã xác minh; không tin `x-user-id` hoặc role do trình duyệt tự cung cấp.
