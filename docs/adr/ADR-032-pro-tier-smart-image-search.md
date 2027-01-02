# ADR-032 · Giới hạn tìm kiếm ảnh thông minh theo tier

Ngày 01/01/2027. Chỉ subscription còn hạn thuộc `PRO`, `VIP` hoặc `ENTERPRISE`
mới được dùng `POST /moments/search`. `FREE`, tier không nhận diện, subscription
hết hạn hoặc không có dữ liệu entitlement đều bị từ chối (fail closed).

Post Service là điểm thực thi quyền, không dựa vào trạng thái UI hay Gateway.
User Service cung cấp tier đang hiệu lực từ subscription projection của user đã
xác thực; Post Service kiểm tra trước cả semantic search lẫn metadata fallback.
Lỗi đọc entitlement không cấp quyền. Phản hồi từ chối dùng HTTP 403, mã `1113`.

Giữ nguyên cách ly dữ liệu hiện có: tìm kiếm chỉ trả ảnh của owner đang đăng nhập.
Các tier được xếp hạng theo quy ước Subscription Service
`FREE < PRO < VIP < ENTERPRISE`; tier mới chưa được xếp hạng sẽ bị từ chối cho
đến khi được khai báo rõ ràng. [Đặc tả](../specs/moments/smart-moment-search.md)
