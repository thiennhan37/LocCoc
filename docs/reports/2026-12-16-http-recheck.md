# Kiểm tra lại độ trễ HTTP gợi ý bạn bè

Ngày 16/12/2026, từ 09 giờ 43 phút (UTC+7). [Báo cáo đối chiếu gần nhất](2026-12-16-b2-http-flutter.md) · [Mẫu đo và thông số](2026-12-16-http-recheck.json) · [Tiêu chí ban đầu](../specs/user/friend-recommendation-validation-plan.md).

**Đạt ngưỡng HTTP khi đã có cache.** Có 15/15 phép so sánh đạt và 5/5 cấu hình đạt ở cả ba đợt. Cả 6.000 lượt đọc đo theo cặp đều trả HTTP 200, trạng thái ready, đúng danh sách và dữ liệu bạn chung.

## So từng đợt với B0

Điều kiện đạt cho mỗi cấu hình là p95 B2 không vượt 1,10 lần p95 B0 trong từng đợt. Mỗi ô có 200 lượt đọc cho mỗi thuật toán. Dùng tỷ lệ chưa làm tròn để kết luận.

| Đồng thời | Số mục | Đợt 1 | Đợt 2 | Đợt 3 | Số đợt đạt |
|---:|---:|---:|---:|---:|---:|
| 1 | 10 | 0,968× | 1,009× | 1,036× | 3/3 |
| 1 | 20 | 0,932× | 1,055× | 0,983× | 3/3 |
| 10 | 20 | 1,023× | 0,998× | 1,076× | 3/3 |
| 25 | 20 | 1,019× | 0,889× | 0,822× | 3/3 |
| 50 | 20 | 1,036× | 1,013× | 1,085× | 3/3 |

## Độ trễ thực tế và thay đổi so với lượt đo trước

Đơn vị ms. P95 gộp tính từ 600 mẫu của từng thuật toán cho từng cấu hình. Mức thay đổi so sánh B2 với lượt đo xen kẽ gần nhất, cùng bài thử. Giá trị âm cho biết thời gian chờ giảm. Dữ liệu gộp mô tả trải nghiệm trong đợt đo, không thay cho tiêu chí từng đợt.

| Đồng thời | Số mục | B2 p95 trước | B0 p95 gộp | B2 p50 gộp | B2 p95 gộp | B2/B0 gộp | Thay đổi B2 |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 10 | 27,24 | 27,77 | 20,37 | 27,64 | 0,995× | +1,5% |
| 1 | 20 | 27,67 | 32,63 | 21,24 | 31,17 | 0,955× | +12,7% |
| 10 | 20 | 111,95 | 141,48 | 77,32 | 162,36 | 1,148× | +45,0% |
| 25 | 20 | 210,61 | 244,12 | 178,51 | 233,63 | 0,957× | +10,9% |
| 50 | 20 | 451,90 | 412,51 | 344,45 | 414,78 | 1,005× | -8,2% |

**Điểm cần theo dõi ở 10 tài khoản.** P95 gộp của B2 bằng 1,148× B0, cao hơn mốc 1,10× nếu áp ngưỡng cho toàn bộ 600 mẫu. Tỷ lệ giữa hai phân vị gộp có thể khác với mọi tỷ lệ theo từng đợt vì thứ tự các mẫu thay đổi khi ghép. Trong 34 phản hồi B2 trên 150 ms, 32 thuộc đợt 3. Cả 28 phản hồi B0 trên 150 ms cũng thuộc đợt 3. Ở đợt đó p95 B0 và B2 cùng tăng lên 185,00 và 199,03 ms. Mốc 150 ms chỉ dùng để mô tả phân bố.

Lượt thứ tư trong 20 lượt phát đồng thời 10 yêu cầu có phản hồi B2 chậm nhất ở cả ba đợt, lần lượt khoảng 271, 403 và 512 ms. Nên đo riêng thời gian xác thực, truy vấn dữ liệu và chờ kết nối cho nhóm tài khoản này trước khi kết luận nguyên nhân. Chưa có bằng chứng rằng độ trễ tuyệt đối đã giảm đồng đều.

## Chi tiết và giới hạn

- Endpoint GET /users/recommendations, cache đã sẵn. Mỗi đợt dựng lại PostgreSQL, Neo4j, Redis và Kafka cục bộ. Hai UserService dùng chung Gateway và dữ liệu xác thực. Tập SNAP seed 3101 gồm 55 hồ sơ, 202 quan hệ. Không bao gồm nhóm trên 500 ứng viên hai bước.
- Mỗi cặp dùng cùng người xem và cỡ trang. Đổi thứ tự B0/B2 sau từng đợt yêu cầu trong bài đo ghép cặp. Với mức 1, dùng cùng người xem và 10 lượt làm nóng. Với mức 10, 25, 50, luân phiên 50 tài khoản, làm nóng một đợt rồi lần lượt đo 20, 8, 4 đợt yêu cầu. Tính p95 theo mẫu thứ ceil(0,95 × n) khi sắp tăng dần.
- Đối chiếu thứ tự với cache của từng tài khoản, số đếm và mẫu bạn chung với quan hệ trong dữ liệu thử. Với người xem mẫu, so thêm cả 48 vị trí với Python. Các phép đo tuần tự có ghi thời gian từng bước và việc tạo cache được lưu riêng, không cộng vào 6.000 lượt.
- Chỉ chạy hai kịch bản SNAP qua Gateway trong mỗi lần chạy. Thứ tự khởi động phần đối chứng riêng là B0 trước ở đợt 1 và 3, B2 trước ở đợt 2. Mỗi đợt dùng một thư mục hoặc tên báo cáo riêng theo [lệnh đo](2026-12-16-b2-http-flutter.md).
- Đây là các đợt yêu cầu ngắn trong môi trường cô lập. Chưa đo tải kéo dài, thời gian mở màn hình Flutter, tải khi cache trống hoặc độ trễ production. Khác biệt giữa các lần chạy có thể do điều kiện máy và mức tải. Không sửa mã dịch vụ trong lần kiểm tra này.
