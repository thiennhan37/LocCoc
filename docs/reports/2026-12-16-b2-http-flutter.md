# LocCoc · Độ trễ gợi ý bạn bè B2

16/12/2026 · SNAP 3101 · Windows · nhánh thử nghiệm, nền 3930c03 và thay đổi chưa commit

**Đạt ngưỡng HTTP khi đã có cache ở cả 5 cấu hình.** P95 B2/B0 cao nhất là 1,040×, dưới mức 1,10×. Ở 50 tài khoản đồng thời, B2 có p95 451,90 ms. Đạt ngưỡng tương đối không có nghĩa là người dùng luôn thấy thẻ đầu trong dưới nửa giây.

## 1. Đối chứng B0 và B2 qua Gateway

B0 dùng số bạn chung, B2 xếp lại nhóm ứng viên bằng Adamic–Adar. Mỗi dòng dưới đây gồm 200 lần đọc mỗi phiên bản. Các cột độ trễ tính bằng mili giây, RPS là số phản hồi mỗi giây trong thời gian chạy từng đợt.

| Tài khoản đồng thời | Cỡ trang | B0 p95 | B2 p50 | B2 p95 | B2 p99 | B2/B0 p95 | B2 RPS |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 10 | 27,55 | 21,02 | 27,24 | 33,36 | 0,989× | 45,55 |
| 1 | 20 | 28,19 | 21,81 | 27,67 | 32,17 | 0,981× | 44,23 |
| 10 | 20 | 115,69 | 90,36 | 111,95 | 133,77 | 0,968× | 90,17 |
| 25 | 20 | 202,46 | 180,36 | 210,61 | 214,02 | 1,040× | 123,72 |
| 50 | 20 | 458,37 | 369,60 | 451,90 | 459,88 | 0,986× | 119,13 |

**2.000/2.000 lượt đọc hợp lệ, không ghi nhận lỗi HTTP.** Mỗi lượt phải trả 200, trạng thái ready, đúng thứ tự ID của cache tương ứng, có đủ số lượng và ba hồ sơ bạn chung đầu tiên nếu có. Đối chiếu thứ tự chuẩn Python cho người xem mẫu, không coi kiểm tra cache của 49 tài khoản còn lại là đối chiếu độc lập toàn bộ thuật toán.

Cụm thử nghiệm dùng 55 hồ sơ SNAP giả, 202 quan hệ, 50 phiên độc lập trên PostgreSQL 17, Neo4j 5.26.33, Redis 7 và Kafka 4.3.1. Hai UserService chạy riêng qua cùng một Gateway, cùng cơ sở xác thực và dữ liệu. Chỉ đổi đích giữa các đợt đã hoàn thành, xen kẽ AB/BA. Mức một người dùng 10 lượt làm nóng, còn các mức 10, 25, 50 dùng một đợt làm nóng rồi đo 20, 8, 4 đợt. Tác vụ đồng bộ chạy thủ công ngoài khoảng tính thời gian; RPS không bao gồm bước đó và kiểm tra kết quả. P99 chỉ để tham khảo, đặc biệt với bốn đợt 50 phiên.

## 2. Tối ưu và mức dao động

Giảm từ năm xuống hai lượt PostgreSQL cho phần kiểm tra người xem và tải trang đầu. Thay đếm toàn bộ bạn bè bằng kiểm tra có ít nhất một bạn đủ điều kiện trong cùng truy vấn kiểm tra tài khoản. Lọc ứng viên, giữ thứ tự và chỉ lưu phiên phân trang nếu còn trang tiếp. Các trang tiếp vẫn đối chiếu chủ sở hữu, thuật toán và hạn dùng. Không bỏ kiểm tra chặn, lời mời, quyền riêng tư hay bằng chứng bạn chung.

| Phép đo tuần tự tách lượt, 50 mẫu mỗi ô | B0 trang 10 | B2 trang 10 | B0 trang 20 | B2 trang 20 |
|---|---:|---:|---:|---:|
| Báo cáo trước đợt này | 32,16 | 41,20 | 35,04 | 50,94 |
| Đo lại trước sửa, B0 trước | 36,24 | 27,76 | 42,71 | 31,48 |
| Sau sửa, B0 trước | 35,00 | 31,82 | 50,83 | 27,93 |
| Sau sửa, B2 trước | 36,74 | 35,22 | 42,16 | 38,20 |

Trong hai lượt B0 chạy trước, p50 B2 trang 10 giảm 23,45 → 21,27 ms và trang 20 giảm 25,94 → 23,32 ms. P95 trang 20 giảm nhưng trang 10 tăng. Vì lượt đo lại trước sửa cũng đạt tỷ lệ, không thể quy toàn bộ chênh lệch so với báo cáo cũ cho mã mới. Dùng bài đo xen kẽ ở mục 1 để đánh giá ngưỡng tương đối.

**Thời gian tính và ghi cache chưa đạt mức tương đương.** Mỗi phiên bản tính lại 50 tài khoản; p95 B0 19,62 ms, B2 28,72 ms, tức 1,464×. Đây là toàn bộ bước tính và công bố cache, không phải thời gian riêng của Neo4j, cũng không phải độ trễ HTTP. Chưa thể kết luận về ngưỡng truy vấn đồ thị 1,20× từ số này. Một lần dựng bài đo ban đầu bị từ chối vì cache cũ khi phát lại sự kiện. Bài đo chính khởi tạo hai phiên bản trước khi thực hiện thay đổi quan hệ; vẫn kiểm tra phiên bản và độ mới.

## 3. Dịch vụ phát triển chạy độc lập và Flutter

Chạy các tiến trình Gateway, Auth, UserService trên loopback với các dịch vụ dữ liệu cục bộ và đồng bộ nền bình thường. Hai tài khoản demo SNAP đăng nhập thật qua API. Hai lượt, mỗi lượt 20 đợt đọc đồng thời hai tài khoản sau một lần chuẩn bị. Cả 80/80 phản hồi đều sẵn sàng và khớp thứ tự từng người. P50 89,13 ms, p95 176,23 ms, p99 225,89 ms, 18,96 yêu cầu/giây. P95 riêng hai lượt là 126,65 và 179,34 ms. Đây là B2 trên môi trường phát triển khác, không ghép với B0 ở mục 1.

**Pixel 9 giả lập, Android 17/API 37, Flutter debug.** Dùng phiên đăng nhập của hai tài khoản trên, luân phiên mở FriendsScreen trực tiếp ở tab Gợi ý, dùng UserApiClient thật qua ADB reverse. Tính từ lúc yêu cầu gắn màn hình đến khi kiểm tra cuối khung hình thấy tên tài khoản đầu tiên nằm trong vùng hiển thị. Không đo từ lúc khởi động ứng dụng, không thao tác màn hình đăng nhập hay điều hướng chính, không đo thời gian GPU hiển thị vật lý. Một lỗi đường dẫn tệp phiên của công cụ được sửa trước lượt đo, không làm phát sinh yêu cầu Flutter.

| Hạng mục | Số lượt | p50 | p95 | Lớn nhất |
|---|---:|---:|---:|---:|
| API từ ứng dụng sau làm nóng | 20 | 282 ms | 479 ms | 766 ms |
| Thẻ đầu tiên sau làm nóng | 20 | 772 ms | 1.349 ms | 1.413 ms |

22/22 lần có thẻ, mỗi lần một yêu cầu danh sách. Hai lần mở đầu của từng phiên lần lượt mất 8.692 ms và 1.641 ms; lưu riêng, không gộp vào 20 mẫu ấm. Hệ thống đang chạy trình giả lập và dịch vụ trên cùng máy nên kết quả debug không đại diện cho bản release trên điện thoại thật.

## 4. Phạm vi và khuyến nghị

Build UserService, kiểm tra kiểu các bài tích hợp với ES2024, 131/131 unit test, 81/81 kiểm thử tích hợp Discovery và Social, 45/45 bài Flutter đều đạt; phân tích Dart không có lỗi. Đã thử lọc trước khi phân trang, con trỏ sai người dùng, sai thuật toán, hết hạn, tài khoản bị đình chỉ và trường hợp không cần lưu phiên.

Giữ B0 mặc định, chỉ bật B2 trong thử nghiệm có kiểm soát. Bước tiếp theo: đo trên thiết bị Android thật bằng bản profile, tách thời gian nhận dữ liệu khỏi dựng thẻ; đo riêng truy vấn đồ thị, ghi cache và bộ lập lịch, sau đó chạy tải bền. Chưa thực hiện soak 60 phút, production, A/B người dùng thật hoặc đo tỷ lệ chấp nhận. Không đổi .env, không commit, không triển khai. Đã đóng các dịch vụ tạm và trình giả lập.

## Tái lập

Dùng fixture seed 3101 theo evaluation/friend_recommendation/README.md. Lệnh PowerShell từ thư mục gốc, Docker đã hoạt động, các gói đã cài:

```powershell
$o=(Resolve-Path evaluation/results/snap-20261216).Path
$env:DISCOVERY_TEST_SNAP_SOCIAL_DATA="$o/demo/social-fixture.json"
$env:DISCOVERY_TEST_SNAP_SOCIAL_REPORT="$o/recheck-b2.json"
$env:DISCOVERY_TEST_SNAP_B0_REPORT="$o/recheck-b0.json"
$env:DISCOVERY_TEST_SNAP_MULTI="true"
$env:DISCOVERY_TEST_SNAP_STAGES="true"
$env:DISCOVERY_TEST_SNAP_B2_FIRST="false"
node scripts/verify-discovery-e2e.mjs social.postgres.e2e-spec.ts -t 'replays' --no-file-parallelism --reporter=verbose
```

Xem trường paired của recheck-b2.json. Vết từng bước chỉ lấy ở pha tuần tự tách lượt 10 và 20 gộp chung, bỏ hook trước khi đo xen kẽ. Với bài Flutter: flutter build apk --debug --no-pub -t tool/b2_live_probe.dart từ MobileApp; chỉ dùng trình giả lập riêng, cổng 18080 loopback đến Gateway qua ADB reverse. Truyền danh sách JSON hai phiên AuthSession demo khác nhau chỉ có access token ngắn hạn vào tệp riêng code_cache/b2-probe.json bằng run-as của ứng dụng debug. Không in token, không lưu vào mã, APK hoặc tài liệu. Khi đọc xong công cụ tự xóa tệp, ghi B2_PROBE và B2_PROBE_DONE. Bỏ hai lần mở đầu, lấy phân vị theo vị trí ceil(q×n). [Mẫu đo và thống kê](2026-12-16-b2-http-flutter.json).
