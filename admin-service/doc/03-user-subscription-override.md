# Bước 3: Quản Lý & Can Thiệp Subscription (User Subscription Override)

## 1. Chức năng & Endpoints
Base path: `/admin/users` và `/admin/subscriptions` (yêu cầu quyền Admin).

| Method | Path | Mô tả |
| :--- | :--- | :--- |
| `GET` | `/admin/subscriptions` | Danh sách subscription toàn hệ thống (phân trang, lọc theo `status`, `tierCode`) |
| `GET` | `/admin/users/{userId}/subscriptions` | Lịch sử gói của 1 user (`userId` phải là UUID hợp lệ) |
| `POST` | `/admin/users/{userId}/override-tier` | Admin cấp/nâng/gia hạn gói thủ công cho user |

## 2. Quy tắc nghiệp vụ Override Tier
1. **Validate đầu vào:**
   - `userId` (path variable) bắt buộc là UUID hợp lệ (`400` nếu sai format).
   - `OverrideTierRequest`: `tierId` (`@NotNull`), `durationDays` (`@NotNull`, `@Min(1)`), `reason` (`@NotBlank`, `@Size(max = 500)`).
   - Kiểm tra `Tier` tồn tại và đang `isActive = true` (nếu tier không tồn tại $\rightarrow$ `404`, nếu bị vô hiệu hóa $\rightarrow$ `400`).
2. **Xử lý Subscription hiện tại:**
   - Tìm subscription đang `ACTIVE` mới nhất của `userId`:
     - Nếu đang `ACTIVE` nhưng `endDate` đã qua (`endDate <= now`): chuyển bản ghi cũ sang `EXPIRED` và tạo bản ghi `ACTIVE` mới (`startDate = now`, `endDate = now + durationDays`).
     - Nếu đang `ACTIVE`, còn hạn (`endDate > now`), và **cùng `tierId`**: gia hạn `endDate = currentEndDate + durationDays`.
     - Nếu đang `ACTIVE`, còn hạn, nhưng **khác `tierId`** (chuyển/nâng gói): đánh dấu bản ghi cũ là `REPLACED` (hoặc `CANCELLED`) và tạo bản ghi mới với `tier` mới, `startDate = now`, `endDate = now + durationDays`, giữ lịch sử rõ ràng và không cộng nhầm thời hạn gói cũ vào gói mới.
     - Nếu chưa có bản ghi `ACTIVE`: tạo mới với `status = ACTIVE`, `startDate = now`, `endDate = now + durationDays`.
3. **Cập nhật Redis Cache chuẩn:**
   - Key: `user:{userId}:tier`
   - Value JSON: `{"tierCode":"<CODE>","expiresAt":<epochMillis>}`
   - TTL: `3600` giây (1 giờ).
4. **Audit Log & Kafka Event:**
   - Ghi `audit_logs` với `action = "OVERRIDE_USER_TIER"`, `targetUserId = userId` (UUID), `detailsJson` tạo bằng `ObjectMapper` (`tierId`, `tierCode`, `addedDays`, `reason`, `startDate`, `endDate`).
   - Bắn Kafka event lên `subscription.events` theo envelope chuẩn với `eventType = "TIER_OVERRIDDEN"`.
