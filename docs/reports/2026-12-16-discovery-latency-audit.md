# Độ trễ gợi ý bạn bè khi trang đã sẵn và khi 50 tài khoản cùng thiếu cache

Ngày 16/12/2026, UTC+7. Mã nền `3930c03` và các thay đổi cục bộ. B0 (`cn_v1`) là mặc định trong mã nguồn, xếp theo số bạn chung. B2 (`aa_pool_v1`) dùng Adamic–Adar để xếp lại ứng viên hai bước. Dữ liệu đo lấy từ Gateway có xác thực, một UserService phục vụ mỗi yêu cầu và container PostgreSQL 17, Neo4j 5.26.33, Redis 7, Kafka 4.3.1 trên loopback. Mạng SNAP seed 3101 có 55 hồ sơ giả lập và 202 quan hệ. [Mẫu đo và thông số](2026-12-16-discovery-latency-audit.json)

## Khi danh sách đã có trong Redis

Mỗi ô có 200 lượt đọc cho từng thuật toán, đổi thứ tự B0/B2 sau mỗi đợt yêu cầu. Với mức một người, cùng tài khoản đọc sau 10 lượt làm nóng. Các mức còn lại luân phiên 50 tài khoản sau một đợt làm nóng. Thời gian tính từ lúc phát GET `/users/recommendations` qua Gateway đến khi nhận phản hồi. Công việc đồng bộ nền được chạy thủ công ngoài cửa sổ đo. Ngưỡng có sẵn của dự án là p95 B2 ≤ 1,10 × p95 B0. P95 lấy mẫu thứ ⌈0,95 × n⌉ sau khi sắp tăng dần.

| Đồng thời | Cỡ trang | B0 p50 (ms) | B2 p50 (ms) | B0 p95 (ms) | B2 p95 (ms) | B2/B0 p95 |
|---:|---:|---:|---:|---:|---:|---:|
| 1 | 10 | 21,71 | 22,23 | 53,22 | 64,24 | 1,207× |
| 1 | 20 | 22,83 | 23,38 | 47,18 | 57,50 | 1,219× |
| 10 | 20 | 92,14 | 90,83 | 182,75 | 149,44 | 0,818× |
| 25 | 20 | 268,33 | 260,64 | 418,45 | 350,98 | 0,839× |
| 50 | 20 | 391,25 | 446,94 | 550,36 | 587,92 | 1,068× |

2.000/2.000 lượt trả HTTP 200, trạng thái `ready`, đúng thứ tự trong cache của người xem, đúng số đếm và mẫu bạn chung. Người xem tham chiếu còn được đối chiếu với thứ tự tính độc lập bằng Python. Hai kịch bản B0 và B2 cũng kiểm tra 48 vị trí qua phân trang và 16 trạng thái quan hệ/quyền hiển thị mỗi bản. 35/35 unit test Discovery đạt. Đợt tối đạt ngưỡng p95 ở 3/5 cấu hình. Ba đợt trước đó đạt 15/15 phép so sánh. Hai kết quả cho thấy độ trễ đuôi dao động theo lần chạy. Chưa đủ căn cứ để mở rộng B2 hoặc quy chênh lệch này cho chi phí xếp hạng trong từng GET. [Ba đợt đối chứng trước](2026-12-16-http-recheck.md)

**Thời gian theo bước.** Đo ngoài bài ghép cặp, 100 mẫu mỗi bước ở một người xem, chia đều trang 10 và 20. P95 của B0/B2 lần lượt là 1,09/1,12 ms để đọc Redis, 4,00/3,75 ms để lấy trang đầu từ PostgreSQL, 12,61/9,49 ms để tìm bạn chung qua Neo4j và 7,74/5,47 ms để PostgreSQL xác minh bằng chứng. Bước kiểm tra tài khoản có bạn mất 2,09/2,11 ms. Lời gọi Neo4j lâu nhất trong năm bước được đo tuần tự. Các phân vị riêng không cộng thành p95 HTTP và chưa xác định được phần chờ khi 50 phiên tranh tài nguyên. Tính rồi ghi cache cho 50 tài khoản mất p95 20,66 ms ở B0 và 26,70 ms ở B2 trong bài gọi trực tiếp, chưa tính chờ trong hàng đợi.

## Khi 50 tài khoản cùng thiếu cache

Mỗi lần chạy dựng cụm riêng, dùng bộ lập lịch thật của UserService, đợi đồ thị sẵn sàng rồi xóa đúng 50 khóa danh sách thử nghiệm. Mỗi tài khoản đọc trang 20 cùng lúc. Nếu nhận `preparing`, trình đo gửi lại theo lịch của FriendsScreen, chờ 2, 4 rồi 8 giây kể từ phản hồi trước. Sau lượt cuối, trình đo dừng phát HTTP và tiếp tục quan sát cache. Một yêu cầu Redis đọc gộp 50 khóa mỗi khoảng 250 ms, tối đa 75 giây. Thời điểm quan sát có gồm khoảng chờ đến lần lấy mẫu kế tiếp. Đây là phiên đã có quan hệ bạn bè, đồ thị đã đồng bộ, một worker đang chạy. Bài đo mô phỏng lịch gọi HTTP của ứng dụng và không dựng giao diện Flutter.

| Thứ tự | Phiên bản | Nhận trang ở lần đầu / thử lại 1 / 2 / 3 | Có trang sau tối đa 4 lần gọi | Hết lượt vẫn trống | Cache xuất hiện p50 / p95 (giây) |
|---|---|---:|---:|---:|---:|
| B0 → B2 | B0 | 0 / 6 / 5 / 10 | 21/50 | 29/50 | 18,46 / 34,53 |
| B0 → B2 | B2 | 0 / 3 / 6 / 10 | 19/50 | 31/50 | 19,37 / 35,36 |
| B2 → B0 | B2 | 0 / 3 / 6 / 9 | 18/50 | 32/50 | 21,26 / 37,25 |
| B2 → B0 | B0 | 0 / 3 / 6 / 10 | 19/50 | 31/50 | 19,40 / 35,43 |

Cả 747 lượt gọi HTTP đều trả 200. Có 77/200 lượt mở nhận được trang và 123/200 lượt mở đã dùng hết số lần thử khi phản hồi cuối còn là `preparing`. Mẫu số là 50 tài khoản chạy lặp lại trên bốn tổ hợp, không phải 200 người độc lập. Trong mỗi tổ hợp, cuối cùng cả 50 khóa đều xuất hiện ở Redis. Khóa cuối cùng được quan sát sau 36,90–39,60 giây. HTTP trả thành công chưa đủ để thống kê số người thực sự nhận được gợi ý. Vì hơn một nửa lượt mở chưa nhận được trang, không thể báo p50 hay p95 thời gian nhận trang qua HTTP cho toàn bộ nhóm trong cửa sổ này.

Kết quả hai thứ tự đều cho thấy phần lớn tài khoản hết lượt thử trong khi worker vẫn tạo cache. Trong bài gọi tính trực tiếp, p95 chỉ ở hàng chục mili giây. Kết hợp với giới hạn 3 tác vụ mỗi 2 giây, đây là lý do ưu tiên kiểm tra nhịp lấy việc. Một người dùng production gặp tình huống này thường xuyên tới đâu còn phụ thuộc tỷ lệ thiếu cache đồng thời, số worker và phân bố số bạn thực tế.

## Hướng cải thiện theo thứ tự

1. **Rút ngắn thời gian đợi worker.** Mã hiện tại đánh thức worker mỗi 2 giây và nhận tối đa 3 tài khoản mỗi lượt. Với một worker, 50 tác vụ cần ít nhất 17 lượt nếu mỗi tài khoản cần tính một lần. Thử cho worker nhận lô tiếp ngay khi lô trước hoàn tất và còn việc đến hạn. Giới hạn số tác vụ đồng thời và thời gian xử lý mỗi đợt. Giữ cơ chế ưu tiên, lease, kiểm tra phiên bản và kiểm tra quyền ngay lúc đọc. Dùng cùng đợt 50 tài khoản để so sánh trước và sau. Mục tiêu thử nghiệm đề xuất là ít nhất 48/50 tài khoản nhận được trang trong lịch thử lại ở mỗi lần chạy, không phát sinh vi phạm quyền hoặc tác vụ bị bỏ sót. Theo dõi cả tuổi tác vụ lâu nhất, p95 lúc cache xuất hiện, p95 GET khi cache sẵn và tải Neo4j. PostgreSQL có hỗ trợ nhiều worker nhận việc bằng `SKIP LOCKED`, cơ chế mà dự án đã dùng. [Mã worker](../../user-service/src/discovery/discovery.runtime.ts) · [PostgreSQL về khóa hàng cho hàng đợi](https://www.postgresql.org/docs/17/sql-select.html#SQL-FOR-UPDATE-SHARE)
2. **Tìm phần chờ trên đường đọc khi tải cao.** Gắn thời gian theo cùng một yêu cầu ở Gateway, lúc lấy kết nối PostgreSQL, truy vấn trang, Neo4j và xác minh bạn chung. Thử trang 10/20 trên tài khoản ít bạn và tài khoản có nhiều bạn. Dùng `PROFILE` cho truy vấn bạn chung để xem số hàng và lượt truy cập dữ liệu, cùng `EXPLAIN (ANALYZE, BUFFERS)` cho truy vấn PostgreSQL. Chỉ sửa bước thể hiện chi phí lớn trên tải mục tiêu. Kiểm tra lại thứ tự, chặn, ẩn và số bạn chung trước khi so p95. [Neo4j về kế hoạch thực thi](https://neo4j.com/docs/cypher-manual/current/planning-and-tuning/execution-plans/) · [PostgreSQL về EXPLAIN](https://www.postgresql.org/docs/17/sql-explain.html)
3. **Đo đến thẻ đầu trên điện thoại thật.** Báo cáo Pixel 9 giả lập ở chế độ debug trước đây có 20 lần mở đã làm nóng, p95 gọi API 479 ms và p95 thấy thẻ đầu 1.349 ms. Tính hiệu thời gian trên từng cặp mẫu cho phần ngoài lời gọi API được p50 548 ms, p95 961 ms. Phần này gồm gắn màn hình, xử lý và quan sát khung hình. Đo trên máy Android thật ở chế độ profile, đánh dấu lúc bấm tab, nhận JSON và khung hình có thẻ đầu. Đo riêng trường hợp cache trống và tỷ lệ phiên kết thúc lịch thử lại mà màn hình vẫn trống. [Mẫu từ trình giả lập](2026-12-16-b2-http-flutter.json) · [Flutter performance profiling](https://docs.flutter.dev/perf/ui-performance)

**Quyết định triển khai.** Giữ B0 làm mặc định và B2 trong thử nghiệm. B2 từng tăng nDCG@10 thêm 2,18 điểm phần trăm trên SNAP. Lợi ích xếp hạng này có giá trị khi người dùng thực sự nhận được trang. Trước khi mở rộng, chạy ít nhất ba đợt ở tải mục tiêu với cả cache sẵn và trống, sau đó phát tải kéo dài theo tốc độ đến cố định và ghi cả lượt không phát kịp. Các đợt ngắn trên cùng một máy chưa đo được khả năng chịu tải sản xuất. Thu thập tỷ lệ thiếu cache thật để ước lượng bao nhiêu phiên gặp vấn đề. [Đánh giá chất lượng trên SNAP](2026-12-16-snap-b0-b2.md) · [Grafana k6 về mô hình tải](https://grafana.com/docs/k6/latest/using-k6/scenarios/concepts/open-vs-closed/)

## Tái lập

Kiểm chứng ngày 16/12 gồm 35 unit test Discovery, 24 widget test trong `smart_discovery_test.dart`, hai kịch bản tích hợp cache sẵn và hai kịch bản cache trống chạy hai lượt đảo thứ tự. Tất cả đều đạt các kiểm tra chức năng. Kiểm tra kiểu TypeScript ở chế độ strict cho tệp tích hợp và các phụ thuộc đạt. Các lần chạy tích hợp dùng bộ lọc tên để chỉ thực thi kịch bản cần đo. Thay đổi của đợt này nằm ở bộ kiểm thử và báo cáo.

Chuẩn bị fixture theo [hướng dẫn đánh giá](../../evaluation/friend_recommendation/README.md). Chạy các lệnh sau ở gốc repo trong một phiên PowerShell mới. Mỗi lần gọi script tự tạo và dọn cụm Docker trên loopback. Tệp thô được ghi vào thư mục kết quả riêng.

```powershell
$run = New-Item -ItemType Directory -Path ("evaluation/results/audit-" + [guid]::NewGuid().ToString("N"))
$env:DISCOVERY_TEST_SNAP_SOCIAL_DATA = (Resolve-Path evaluation/results/snap-20261216/demo/social-fixture.json).Path
$env:DISCOVERY_TEST_SNAP_SOCIAL_REPORT = Join-Path $run.FullName "warm-b2.json"
$env:DISCOVERY_TEST_SNAP_B0_REPORT = Join-Path $run.FullName "warm-b0.json"
$env:DISCOVERY_TEST_SNAP_MULTI = "true"
$env:DISCOVERY_TEST_SNAP_STAGES = "true"
node scripts/verify-discovery-e2e.mjs social.postgres.e2e-spec.ts -t replays --no-file-parallelism

$env:DISCOVERY_TEST_SNAP_STAGES = "false"
$env:DISCOVERY_TEST_SNAP_MULTI = "false"
$env:DISCOVERY_TEST_SNAP_COLD_BURST = "true"
foreach ($order in @("false", "true")) {
  $env:DISCOVERY_TEST_SNAP_B2_FIRST = $order
  $env:DISCOVERY_TEST_SNAP_SOCIAL_REPORT = Join-Path $run.FullName "cold-b2-first-$order-B2.json"
  $env:DISCOVERY_TEST_SNAP_B0_REPORT = Join-Path $run.FullName "cold-b2-first-$order-B0.json"
  node scripts/verify-discovery-e2e.mjs social.postgres.e2e-spec.ts -t "cold recommendation burst" --no-file-parallelism
}
```
