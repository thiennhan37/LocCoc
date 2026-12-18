# Hàng đợi gợi ý bạn bè sau tối ưu

Ngày 16/12/2026, UTC+7 · [Số đo trước khi sửa](2026-12-16-discovery-latency-audit.md) · [Mẫu đo sau khi sửa và đối chiếu](2026-12-16-discovery-queue.json)

**Cả bốn lượt kiểm thử đều có 50/50 tài khoản nhận được gợi ý trước khi hết lịch tự thử lại.** Mục tiêu ban đầu là 48/50 mỗi lượt. Trước khi tối ưu, chỉ 18–21 tài khoản mỗi lượt nhận được trang trong cùng khoảng chờ. Tổng cộng, 77/200 lượt mở có kết quả trước khi sửa và 200/200 sau khi sửa. Đây là 50 tài khoản giả lập dùng lại ở hai thuật toán và hai thứ tự chạy.

## Khi 50 tài khoản đồng thời mở tab và đều thiếu cache

Mỗi hàng là một cặp phép đo trước và sau cho cùng thuật toán, thứ tự chạy và dữ liệu. P95 là giá trị thứ 48 trong 50 mẫu sắp tăng dần. Cột cuối đo từ lúc bắt đầu đợt đến lúc nhận trang đầu có dữ liệu qua Gateway, gồm cả các lần chờ tự thử lại.

| Thứ tự | Thuật toán | Có trang trước → sau | P95 có cache trước → sau (giây) | Giảm | P95 nhận trang sau sửa (giây) |
|---|---|---:|---:|---:|---:|
| B0 rồi B2 | B0 | 21 → 50 | 34,53 → 4,77 | 86,2% | 7,12 |
| B0 rồi B2 | B2 | 19 → 50 | 35,36 → 2,08 | 94,1% | 2,90 |
| B2 rồi B0 | B2 | 18 → 50 | 37,25 → 6,36 | 82,9% | 8,53 |
| B2 rồi B0 | B0 | 19 → 50 | 35,43 → 4,49 | 87,3% | 7,04 |

Trước khi sửa, cả bốn lượt đều có hơn một nửa số tài khoản hết lượt thử và vẫn nhận `preparing`. Vì vậy p95 thời gian nhận trang của nhóm ban đầu chưa xác định được. Mức giảm trong bảng tính trên thời gian quan sát thấy khóa Redis của từng tài khoản. Sau sửa, 73 lượt mở nhận được trang ở lần thử lại thứ nhất và 127 ở lần thứ hai. Tổng số GET giảm từ 747 còn 527, tương đương 29,5%. Độ trễ giữa các lần chạy vẫn dao động, đặc biệt với B2.

## Khi cache đã sẵn

Đợt đo lại có 2.000/2.000 lượt đọc đúng trạng thái, thứ tự theo cache, số đếm và mẫu bạn chung. Ở mức 50 tài khoản, mỗi thuật toán có 4 đợt × 50 yêu cầu cho trang 20 mục, xen kẽ thứ tự B0/B2. P95 qua Gateway giảm từ 550,36 xuống 428,30 ms ở B0 và từ 587,92 xuống 375,83 ms ở B2. Cả 5 cấu hình ghép cặp đều đạt p95 B2 ≤ 1,10 × B0 trong lần đo này. Bài đo chạy đồng bộ nền thủ công ngoài cửa sổ đo nên chênh lệch có thể đến từ điều kiện máy. Chưa xác định được tác động của việc xử lý nhiều lô lên các lượt đọc cache sẵn diễn ra cùng lúc.

## Cơ chế và giới hạn

Worker cũ nhận một lô tối đa 3 tài khoản mỗi 2 giây. Để tính cho 50 tài khoản, worker phải trải qua ít nhất 17 lần đánh thức. [Worker mới](../../user-service/src/discovery/discovery.runtime.ts) có thể nhận ngay lô tiếp sau khi mọi tác vụ trong lô hiện tại đã hoàn tất. Mỗi lượt đánh thức có ngân sách một giây để bắt đầu tối đa 20 lô. Một lô đã nhận được phép chạy đến khi kết thúc. Hai giới hạn này cho phép xử lý tới 60 việc nếu các lô chạy nhanh, đồng thời giới hạn số lần truy vấn khi hàng đợi liên tục có việc.

Mỗi worker tính tối đa 3 tài khoản song song. Trước khi lấy lô mới, worker kiểm tra trạng thái dừng, Neo4j, độ mới của dữ liệu và Redis. Khi một thao tác xác nhận bị lỗi, worker đợi các tác vụ còn lại kết thúc trước khi nhường lượt. Hàng đợi tiếp tục ưu tiên yêu cầu trực tiếp, dùng lease 30 giây, kiểm tra phiên bản yêu cầu và lùi thời điểm thử lại khi tính thất bại. [Đặc tả](../specs/user/smart-friend-discovery.md) · [Kiểm thử worker](../../user-service/src/discovery/discovery.runtime.spec.ts)

## Phương pháp và phạm vi

Build UserService, kiểm tra kiểu và lint hai tệp worker đều đạt. Bộ unit test UserService đạt 136/136, gồm 5 ca mới cho xử lý theo lô. Tích hợp Discovery đạt 33/33, gồm tranh chấp lease giữa các worker, yêu cầu mới trong khi đang tính và thử lại khi khóa Redis bận. Hai lượt đảo thứ tự cache trống và một lượt cache sẵn đều hoàn tất, mỗi lượt chạy hai kịch bản SNAP qua Gateway. Các cụm thử nghiệm đã được thu dọn.

Đã đối chiếu SHA-256 của tám tệp nguồn và fixture trước khi sửa với [dữ liệu gốc](2026-12-16-discovery-latency-audit.json). Sau sửa, trong tám tệp này chỉ mã worker thay đổi. Chạy từ nền Git `3930c03` có chỉnh sửa cục bộ, theo [lệnh tái lập](2026-12-16-discovery-latency-audit.md#tái-lập). Mỗi thứ tự chạy có cụm Docker tạm riêng, gồm PostgreSQL 17, Redis 7, Neo4j 5.26.33 và Kafka 4.3.1. Dữ liệu SNAP seed 3101 gồm 55 hồ sơ, 202 quan hệ. B0 dùng số bạn chung và B2 dùng Adamic–Adar.

Kịch bản thiếu cache chạy một worker thật khi đồ thị đã sẵn sàng. Trình đo xóa 50 khóa thử nghiệm, đọc trang 20 mục qua Gateway có xác thực, quan sát Redis khoảng mỗi 250 ms và mô phỏng thời gian chờ 2, 4, 8 giây sau mỗi phản hồi `preparing`. P95 có cache gồm cả khoảng chờ đến lần quan sát kế tiếp. Đây là phép đo ngắn trên máy cục bộ. Hiệu năng khi cả hệ thống chịu tải liên tục, tác động đến CPU của Neo4j và thời điểm thẻ hiển thị trên điện thoại thật cần được đo riêng.
