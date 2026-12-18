# Chạy lại đề xuất bạn bè B2 và kiểm thử thao tác

Ngày 13/12/2026, B2 (`aa_pool_v1`) đạt **57,71% nDCG@10**, tăng **2,18 điểm phần trăm** so với B0 (`cn_v1`). Luồng Gateway trên dữ liệu mẫu xác nhận ẩn, hủy lời mời gửi đi, từ chối lời mời đến, chặn, bỏ chặn, chấp nhận, hủy bạn bè và tùy chọn riêng tư. Tất cả 100 lượt đọc top 10 từ cache đều thành công qua hai lần chạy, với **p50 từ 31,75 đến 33,08 ms** và **p95 từ 42,62 đến 48,71 ms**.

## Chất lượng xếp hạng

Đồ thị Stanford SNAP ego-Facebook có 4.039 nút và 88.234 cạnh vô hướng. Mỗi seed từ 3101 đến 3105 dùng 70.588 cạnh train và giữ lại 17.646 cạnh để kiểm tra. Các chỉ số lấy trung bình trên người có cạnh kiểm tra trong từng split, rồi lấy trung bình trên năm split. B2 lấy tối đa 500 ứng viên theo số bạn chung, xếp lại nhóm hai bước bằng Adamic–Adar và bổ sung ứng viên ba bước khi còn chỗ. Đây là kết quả khôi phục cạnh bị giữ lại trong đồ thị tĩnh. Tập dữ liệu thiếu nhãn hành vi chấp nhận lời mời. [Stanford SNAP](https://snap.stanford.edu/data/egonets-Facebook.html) · [Đặc tả](../specs/user/adamic-adar-recommendations.md)

| Chỉ số | B0 | B2 | Chênh lệch (điểm %) |
|---|---:|---:|---:|
| Precision@10 | 34,83% | 35,78% | +0,95 |
| Recall@10 | 48,64% | 50,73% | +2,09 |
| nDCG@10 | 55,53% | 57,71% | +2,18 |
| HitRate@10 | 89,48% | 90,83% | +1,35 |
| Tỷ lệ đủ 10 đề xuất | 99,45% | 99,45% | 0,00 |
| Recall của tập ứng viên tối đa 500 | 98,10% | 98,10% | 0,00 |

B2 đạt nDCG@5 **57,86%** và nDCG@20 **60,11%**. B2 tăng nDCG@10 ở cả năm seed, từ **+2,04** đến **+2,35** điểm phần trăm. Độ lệch chuẩn mẫu của nDCG@10 của B2 là **0,28** điểm phần trăm. [CSV kết quả](../../evaluation/results/b2-snap-rerun/quality/summary.csv) · [JSON theo seed](../../evaluation/results/b2-snap-rerun/quality/report.json)

## Thao tác qua Gateway

Kịch bản dùng 55 hồ sơ giả lập và 202 quan hệ bạn bè từ phần train seed 3101. `demo_004` có 6 bạn trực tiếp và 48 ứng viên hai bước. Bảng ghi lượt chạy ban đầu với chính sách ẩn 90 ngày. Hai cột xuất hiện thể hiện mỗi bên có nhìn thấy bên kia trong danh sách đề xuất hay không. [Lượt kiểm thử chính sách 14 ngày](#kiểm-thử-lại-sau-khi-đổi-thời-hạn-ẩn)

| Trạng thái sau thao tác | Đối tượng | Người xem thấy đối tượng | Đối tượng thấy người xem | Tổng đề xuất của người xem |
|---|---|:---:|:---:|---:|
| Ban đầu | `demo_044` | Có | Có | 48 |
| Ẩn đề xuất trong 90 ngày | `demo_044` | Không | Có | 47 |
| Lời mời đang chờ | `demo_037` | Không | Không | 46 |
| Hủy lời mời đã gửi, loại trong 7 ngày | `demo_037` | Không | Không | 46 |
| Từ chối lời mời đến, loại trong 30 ngày | `demo_006` | Không | Không | 45 |
| Chặn, tự hủy lời mời đang chờ | `demo_001` | Không | Không | 44 |
| Bỏ chặn | `demo_001` | Có | Có | 45 |
| Chấp nhận, xuất hiện trong danh sách bạn bè | `demo_002` | Không | Không | 44 |
| Hủy kết bạn, loại trong 30 ngày | `demo_002` | Không | Không | 44 |
| Ẩn thông tin bạn chung | `demo_003` | Có | Có | 44 |
| Tắt xuất hiện trong đề xuất | `demo_003` | Không | Có | 43 |
| Bật lại xuất hiện | `demo_003` | Có | Có | 44 |
| Mô phỏng hết hạn bốn phản hồi | 4 đối tượng | Có | Có | 48 |

Ẩn lặp lại giữ nguyên thời điểm hết hạn. Khi chặn, cả hai chiều đọc hồ sơ trả HTTP 404. Sau khi bỏ chặn, lời mời cũ vẫn ở trạng thái `CANCELLED`. Khi ẩn bạn chung, API trả `hidden`, không có số đếm hay danh sách. Kịch bản đặt thời điểm hết hạn của các phản hồi trong cơ sở dữ liệu thử nghiệm về quá khứ và xác nhận toàn bộ thứ tự 48 ứng viên ban đầu được phục hồi qua API. Các thao tác đi qua Gateway có xác thực, PostgreSQL, Neo4j, Redis và Kafka trong môi trường cô lập. [Kết quả từng bước](../../evaluation/results/b2-snap-rerun/demo/social-run.json)

## Độ trễ và kiểm chứng Neo4j

Mỗi lần chạy Gateway có năm lượt làm nóng và 50 lượt đo nối tiếp sau khi cache sẵn sàng. Cả hai lần chạy cho cùng 16 ảnh chụp trạng thái và 0 lỗi HTTP trong phép đo. Thời gian gồm HTTP từ trình kiểm thử, Gateway, đọc cache và tải thông tin hiển thị. [Lượt độc lập](../../evaluation/results/b2-snap-rerun/demo/social-run.json) · [Lượt xác nhận](../../evaluation/results/b2-snap-rerun/demo/social-confirmation.json)

Trên toàn bộ đồ thị train seed 3101, Neo4j khớp thứ tự, tập ứng viên và khoảng cách với NumPy cho B0/B2/B3 ở bốn hồ sơ tải. Sai số điểm tuyệt đối tối đa được phép là 10⁻¹⁰. Lượt tích hợp đầu ghi nhận một truy vấn ba bước vượt giới hạn 3 giây. Lượt Neo4j độc lập đạt cả 4 ca, trong đó có phép đo lại sau khi xóa cache kế hoạch truy vấn.

| Hồ sơ tải | Bạn trực tiếp | Ứng viên hai bước | B0 p50 / p95 | B2 p50 / p95 |
|---|---:|---:|---:|---:|
| Nhiều bạn | 840 | 930 | 374,95 / 631,09 ms | 373,67 / 594,35 ms |
| Vượt giới hạn 500 | 23 | 1.109 | 127,23 / 188,72 ms | 136,72 / 175,72 ms |

Mỗi tổ hợp tải và thuật toán có 30 lượt nối tiếp, với thứ tự thuật toán luân phiên. Có 0 lỗi trên 180 lượt đo B0/B2/B3. Số đo tính thời gian `GraphClient` qua HTTP sau khi xóa cache kế hoạch. Cache dữ liệu của Neo4j và hệ điều hành có thể vẫn nóng. Môi trường đo dùng Neo4j Community 5.26.33 trong Docker với heap 256–512 MiB và page cache 256 MiB. Kết quả áp dụng cho máy thử và tải tuần tự. [JSON phép đo](../../evaluation/results/b2-snap-rerun/neo4j-measurements.json)

Lượt tích hợp cuối đạt 79 ca. Ca đo độ trễ Neo4j chạy riêng và đã đạt trong lượt 4 ca ở trên. Bộ unit có 129 ca UserService và 13 ca Python đạt. Các tệp fixture tạo lại có cùng SHA-256 với bộ đã chạy.

## Bộ dữ liệu minh họa

Mạng con gồm toàn bộ các nút cách `demo_004` tối đa hai bước trong đồ thị train, cùng mọi cạnh train nối giữa các nút đó. Người xem được chọn vì mạng con vừa kích thước kiểm thử và B0/B2 có thứ tự top 10 khác nhau. Hồ sơ dùng tên giả và UUID ổn định. Các lời mời, chặn và tùy chọn riêng tư do kịch bản tạo qua API. Điểm Adamic–Adar và nhãn cạnh giữ lại nằm trong dữ liệu phân tích cục bộ.

| Hồ sơ | Hạng B0 | Hạng B2 | Bạn chung | Bậc của các bạn chung | Điểm Adamic–Adar | Có cạnh giữ lại |
|---|---:|---:|---:|---|---:|:---:|
| `demo_044` | 2 | 1 | 4 | 3, 4, 7, 53 | 2,397 | Không |
| `demo_037` | 1 | 2 | 4 | 4, 6, 7, 53 | 2,045 | Có |
| `demo_006` | 3 | 3 | 2 | 6, 53 | 0,810 | Không |

`demo_044` vượt `demo_037` vì bạn chung bậc 3 đóng góp nhiều điểm hơn bạn chung bậc 6, dù cả hai có bốn bạn chung. Ca minh họa này cũng cho thấy B2 có thể đưa một cạnh giữ lại xuống hạng thấp hơn với một người xem cụ thể.

- [55 hồ sơ mẫu](../../evaluation/results/b2-snap-rerun/demo/profiles.csv) và [202 quan hệ bạn bè](../../evaluation/results/b2-snap-rerun/demo/friendships.csv).
- [10 đề xuất cùng thứ hạng và điểm](../../evaluation/results/b2-snap-rerun/demo/top10.csv) và [fixture để chạy lại](../../evaluation/results/b2-snap-rerun/demo/social-fixture.json).
- [Lệnh tái lập benchmark và kịch bản Gateway](../../evaluation/friend_recommendation/README.md#b2-friendship-actions-on-a-snap-training-slice). Dữ liệu chi tiết được tạo trong thư mục kết quả cục bộ.

## Kiểm thử lại sau khi đổi thời hạn ẩn

Chính sách hiện hành loại đề xuất khỏi danh sách của người bấm ẩn trong **14 ngày**. Một lần ẩn lặp trong thời gian này giữ nguyên ngày hết hạn. Migration `1797120000000` áp ngưỡng 14 ngày từ ngày ẩn gốc cho các bản ghi `DISMISS` đang hiệu lực. Nếu thời hạn mới đã qua, đề xuất có thể xuất hiện lại khi hồ sơ còn đủ điều kiện.

- PostgreSQL xác nhận lượt ẩn còn hiệu lực được rút về 14 ngày tính từ ngày tạo. Lượt ẩn đã qua 14 ngày hết hiệu lực. Thời hạn vốn ngắn hơn được giữ theo ngày hết hạn đã ghi.
- Trên Gateway, `demo_004` ẩn `demo_044` và còn 47 đề xuất, trong khi `demo_044` vẫn thấy `demo_004`. Khi mô phỏng hết hạn, danh sách phục hồi đủ 48 đề xuất theo thứ tự ban đầu. Cả 16 trạng thái của kịch bản đều khớp với lượt trước.
- Lượt này đạt **80 ca tích hợp**, **129 unit test UserService** và **13 ca Python**. Phép đo plan-cold trong bộ tích hợp được bỏ qua. Benchmark top 10 từ cache có **50/50 lượt thành công**, p50 **38,33 ms**, p95 **72,98 ms**. [JSON lượt chạy 14 ngày](../../evaluation/results/b2-snap-dismiss-14d/social-run.json)
