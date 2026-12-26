# Bước 5: Thống Kê Tổng Quan, Health Check & Di Trú DB (Analytics & Health)

## 1. Thống kê tổng quan (`/admin/reports`)
| Method | Path | Mô tả |
| :--- | :--- | :--- |
| `GET` | `/admin/reports/overview` | Trả về `DashboardOverviewResponse` |
| `GET` | `/admin/reports/tiers-distribution` | Trả về `List<TierDistributionResponse>` gồm số hội viên và doanh thu quy đổi/tháng theo từng gói |

### Quy tắc tối ưu hiệu năng
- Không dùng `tierRepository.findAll()` hay `subscriptionRepository.findAll()` để đếm toàn bộ bảng trong bộ nhớ Java.
- Dùng các truy vấn tổng hợp trên Repository (`count()`, `countByIsActiveTrue()`, `countByStatus(...)`, `GROUP BY t.id, t.code, t.name, t.price`) để tính:
  - Tổng số gói, số gói đang hoạt động.
  - Tổng số subscription, số subscription `ACTIVE` (và còn hạn `endDate > now`).
  - Tổng số báo cáo `PENDING`, tổng audit log.
  - Phân bổ số người dùng và doanh thu ước tính theo từng gói.
- `estimatedMonthlyRevenue` chỉ tính subscription `ACTIVE` còn hạn thuộc tier đang active, giá dương và chu kỳ hợp lệ; bỏ gói complimentary `FREE`. Chuẩn hóa từng gói theo chu kỳ 30 ngày (`price * 30 / durationDays`) rồi làm tròn tổng đến 2 chữ số thập phân.
- `monthlyRevenue` trên mỗi phần tử `tiers-distribution` dùng cùng quy tắc, nhưng tính riêng theo gói; không tính tier miễn phí, tier ngừng hoạt động hoặc subscription hết hạn. Gói có thời hạn chờ chưa được tính cho đến khi bắt đầu hoạt động.
- `activeSubscriptions` trên dashboard chỉ đếm hội viên trả phí còn hạn (tier có giá dương, không phải `FREE`). Payment Service đồng bộ thay đổi qua `subscription.events`; consumer Admin dùng group riêng đọc lại event còn được Kafka lưu và upsert theo `payment_subscription_id`.

## 2. Health Check
- Thêm `HealthController` cho `GET /` và `GET /health` (nằm ngoài `/admin/**`, không yêu cầu Admin header) trả về trạng thái service, tên `admin-service` và timestamp hiện tại.

## 3. Di trú cơ sở dữ liệu MySQL (`admin_db`)
- Script bootstrap MySQL hiện có là `docker/mysql/init-databases.sql` (không có `Database/init-databases.sql`). Trong nhánh `USE admin_db`, phải tạo DDL cho cả `tiers` và `user_subscriptions` **trước** `INSERT IGNORE INTO tiers`; hai bảng cùng tên trong `payment_db` không tạo bảng trong `admin_db`.
- DDL khởi tạo mới cho `admin_db` phải khớp entity hiện hành: `tiers` dùng numeric `id`; `user_subscriptions` dùng numeric `id`/`tier_id`, nhưng `user_id` và `updated_by_admin_id` dùng UUID `VARCHAR(36)`. Các trường admin/user trong `audit_logs` và `system_reports` cũng dùng UUID (`VARCHAR(36)`); `system_reports.target_id` dùng `VARCHAR(64)` để chứa UUID hoặc ID chuỗi của POST/COMMENT/CHAT.
- Không dùng `BIGINT`/`Long` cho định danh account từ Auth/User ở schema hoặc API. `BIGINT` vẫn phù hợp cho ID nội bộ của tier, subscription, report, audit log và order.
- Các cột `user_id` trong DDL `payment_db` cũng được khai báo `VARCHAR(36)` để không biến đổi UUID toàn hệ thống thành ID số. Mã Payment hiện có cần được nâng cấp đồng bộ trước khi sử dụng schema UUID này; không xem thay đổi bootstrap là migration dữ liệu cũ.
- Cung cấp script `src/main/resources/db/migration-uuid-v2.sql` để chuyển các cột identity account từ `BIGINT` sang `VARCHAR(36)` khi nâng cấp; giữ `system_reports.target_id` ở `VARCHAR(64)` vì có thể là ID của nhiều loại đối tượng.
- Cung cấp script `src/main/resources/db/migration-payment-subscription-sync-v3.sql` để thêm khóa tham chiếu subscription từ Payment vào `admin_db`; chạy migration trên DB hiện hữu trước khi khởi động bản Admin mới ở production (`ddl-auto=validate`).
- `CREATE TABLE IF NOT EXISTS` chỉ đảm bảo bootstrap trên database mới; nó không đổi kiểu cột trong database đã tồn tại. Database/volume cũ cần migration có backup, chuyển đổi dữ liệu và kiểm tra FK/index riêng; không xóa volume để chạy lại init script.
