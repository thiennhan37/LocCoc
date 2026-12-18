# Adamic–Adar cho đề xuất bạn bè LocCoc

Ngày 2026-12-13 · [Đặc tả và ngưỡng đã đăng ký](../specs/user/adamic-adar-recommendations.md) ·
[ADR-026](../adr/ADR-026-adamic-adar-recommendations.md) ·
[Lệnh tái lập](../../evaluation/friend_recommendation/README.md)

**Quyết định.** Giữ B0 `cn_v1` mặc định trong source. Chọn B2
`aa_pool_v1` cho đồ án và pilot có kiểm soát. B2 tăng 2,178 điểm phần trăm
nDCG@10 trên năm split mới; runtime thử nghiệm đã qua kiểm tra chức năng.
Kết quả plan-cold trên SNAP thay đổi giữa hai lần đo và lần đầu có tải
vượt ngưỡng 1,2×. B3 có điểm offline cao nhất và cũng vượt ngưỡng ở hub
khi đo lại. Source và cấu hình mẫu đã có B2/B3 để thử; runtime đang phục vụ
chưa được triển khai hoặc chuyển thuật toán trong lượt này.

## Công thức và cách đọc kết quả

Mỗi đỉnh trong đồ thị là một người, mỗi cạnh vô hướng là một tình bạn.
Một người cách **hai bước** có ít nhất một bạn chung với người xem. Một người
**chỉ có đường ba bước** được nối qua hai người trung gian. Hệ thống giữ tối
đa 500 ứng viên cho mỗi người và đặt nhóm hai bước lên đầu. Top 10 là 10 đề
xuất đầu tiên mà người dùng có thể thấy sau kiểm tra dữ liệu hiện hành.

AA cộng `1 / ln(degree)` cho mỗi bạn chung riêng biệt. Nếu X có hai bạn
chung bậc 21 thì điểm X là `2 / ln(21) ≈ 0,657`. Nếu Y có một bạn chung
bậc 3 thì điểm Y là `1 / ln(3) ≈ 0,910`. Common Neighbors xếp X trước;
AA xếp Y trước vì kết nối chung có ít hàng xóm hơn. Degree trong ứng dụng
đếm hàng xóm active riêng biệt trên đồ thị FRIEND vô hướng. Bộ lọc cầu nối
áp dụng khi chọn đường hợp lệ; PostgreSQL xác minh đích và dữ liệu giải
thích theo quyền hiện hành. Điểm AA dùng nội bộ để xếp hạng.
[NetworkX](https://networkx.org/documentation/stable/reference/algorithms/generated/networkx.algorithms.link_prediction.adamic_adar_index.html) ·
[Liben-Nowell và Kleinberg](https://www.cs.cornell.edu/home/kleinber/link-pred.pdf)

Thí nghiệm giấu ngẫu nhiên khoảng 20% cạnh ở **cả hai chiều** rồi dùng 80%
còn lại để chọn ứng viên và tính điểm. **Precision@K** là số cạnh giấu khôi
phục được trong K vị trí, chia K kể cả khi thiếu vị trí. **Recall@K** chia
cho mọi cạnh giấu của người đó. **HitRate@K** đo tỷ lệ có ít nhất một cạnh
khớp, còn **nDCG@K** thưởng cho cạnh khớp xuất hiện sớm và chuẩn hóa theo
thứ tự lý tưởng của toàn bộ đáp án. Candidate recall đo truy hồi trên tối
đa 500 ứng viên trước khi xem top K. Coverage đo tỷ lệ có ít nhất một mục
hoặc có đủ K mục. Đây là phép đo khôi phục cạnh từ ảnh chụp tĩnh. Xác suất
kết bạn và tỷ lệ chấp nhận lời mời cần nhãn sự kiện theo thời gian. Một vị
trí chưa khớp có thể chứa mối quan hệ chưa được quan sát.

## Dữ liệu và phạm vi

- **SNAP ego-Facebook** có 4.039 nút và 88.234 cạnh vô hướng, không trùng và
  không có self-loop. Hash archive đã được đối chiếu với hash pin từ bản
  tải HTTPS. Mỗi split có 70.588 cạnh train và 17.646 cạnh ẩn. Seed 3101–3105
  có lần lượt 3.692, 3.695, 3.644, 3.671, 3.647 người có đáp án. Số người
  thiếu đáp án lần lượt là 347, 344, 395, 368, 392. Ba seed 42, 2026, 2027
  tái lập báo cáo trước. Cả tám split dùng chung một mạng, và kết quả cũ đã
  ảnh hưởng đến việc chọn hướng AA. Dữ liệu ego-network giới hạn khả năng
  khái quát. Trang SNAP cung cấp cách trích dẫn McAuley và Leskovec (2012)
  và thông tin ẩn danh, chưa ghi giấy phép sử dụng lại. Bản sao Zenodo ghi
  CC0 cho archive riêng của họ.
  [SNAP](https://snap.stanford.edu/data/egonets-Facebook.html) ·
  [Zenodo](https://zenodo.org/records/58186)
- **SocioPatterns HighSchool2013** là khảo sát độc lập ở một trường tại
  Marseilles. Từ 668 đề cử có hướng, giữ 262 cặp đề cử qua lại trong tập
  134 ID. Mỗi split mới có 210 cạnh train và 52 cạnh ẩn, với 66–75 người có
  đáp án và 59–68 người thiếu đáp án. Đồ thị nhỏ và có sai lệch tự báo cáo.
  Nguồn do SocioPatterns cung cấp theo CC BY-NC-SA 3.0. Báo cáo dùng dữ liệu
  tổng hợp. [SocioPatterns](https://sociopatterns.org/datasets/high-school-contact-and-friendship-networks/) ·
  [Mastrandrea, Fournet và Barrat (2015)](https://doi.org/10.1371/journal.pone.0136497)
- Offline giả định mọi người hợp lệ. Kết quả chính lấy macro trên từng
  người trong split, rồi trung bình số học của năm split. So sánh theo cặp
  dùng chung người và nhãn. SD dùng độ lệch chuẩn mẫu của các giá trị
  macro theo split. Các split và người trong một mạng có phụ thuộc nhau.
  Dữ liệu và kết quả cấp người được giữ trong thư mục Git ignored.

## Chất lượng trên năm split mới của SNAP

Giá trị trong bảng là phần trăm. Coverage dương là 99,46% cho B0–B4 và
random ứng viên ở cả ba K, và 100% cho random toàn cục. Các phương án trừ
B3, B4 và random toàn cục có cùng candidate Recall@500 98,10% và trung
bình 475,8 ứng viên. B3 đạt 98,27% với 475,8 ứng viên; B4 đạt 97,38% với
379,2 ứng viên; random toàn cục đạt 12,41% với 500 ứng viên.

| K | Phương án | Precision | Recall | nDCG | HitRate | Đủ K |
|---:|---|---:|---:|---:|---:|---:|
| 5 | B0 CN | 44,44 | 35,73 | 55,60 | 84,10 | 99,46 |
| 5 | B1 AA lịch sử | 45,95 | 37,60 | 57,85 | 86,02 | 99,46 |
| 5 | B2 AA sau cap | 45,96 | 37,62 | 57,86 | 86,03 | 99,46 |
| 5 | B3 AA trước cap | 45,96 | 37,63 | 57,87 | 86,04 | 99,46 |
| 5 | B4 AA hai bước | 45,95 | 37,60 | 57,86 | 86,02 | 98,86 |
| 5 | Random toàn cục | 0,25 | 0,13 | 0,26 | 1,22 | 100,00 |
| 5 | Random ứng viên | 2,05 | 1,15 | 2,20 | 9,41 | 99,46 |
| 10 | B0 CN | 34,83 | 48,64 | 55,53 | 89,48 | 99,45 |
| 10 | B1 AA lịch sử | 35,77 | 50,69 | 57,69 | 90,80 | 99,45 |
| 10 | B2 AA sau cap | 35,78 | 50,73 | 57,71 | 90,83 | 99,45 |
| 10 | B3 AA trước cap | 35,78 | 50,75 | 57,72 | 90,85 | 99,45 |
| 10 | B4 AA hai bước | 35,77 | 50,70 | 57,70 | 90,81 | 98,11 |
| 10 | Random toàn cục | 0,24 | 0,24 | 0,28 | 2,36 | 100,00 |
| 10 | Random ứng viên | 2,01 | 2,30 | 2,49 | 16,92 | 99,45 |
| 20 | B0 CN | 25,70 | 62,84 | 58,02 | 93,18 | 99,42 |
| 20 | B1 AA lịch sử | 26,21 | 64,74 | 60,09 | 94,05 | 99,42 |
| 20 | B2 AA sau cap | 26,22 | 64,80 | 60,11 | 94,10 | 99,42 |
| 20 | B3 AA trước cap | 26,22 | 64,83 | 60,13 | 94,13 | 99,42 |
| 20 | B4 AA hai bước | 26,21 | 64,74 | 60,10 | 94,06 | 96,95 |
| 20 | Random toàn cục | 0,24 | 0,48 | 0,36 | 4,60 | 100,00 |
| 20 | Random ứng viên | 2,01 | 4,61 | 3,23 | 29,19 | 99,42 |

**B3 có nDCG@10 cao nhất.** So với B0, B3 tăng **2,193 điểm phần trăm**;
B2 tăng **2,178 điểm phần trăm** cùng với Precision@10 +0,947 và Recall@10
+2,094 điểm phần trăm. B2 thắng B0 cả năm split, với delta nDCG@10 lần lượt
+2,210 / +2,042 / +2,122 / +2,346 / +2,171 điểm phần trăm. SD nDCG@10 của
B0/B2/B3 là 0,367 / 0,279 / 0,295 điểm phần trăm. B3 hơn B2 chỉ 0,014 điểm
phần trăm nDCG@10 và 0,172 điểm phần trăm candidate recall. B4 trượt cổng
candidate recall (−0,712) và độ phủ đủ 10 (−1,335 điểm phần trăm). Với ba
seed cũ, B0/B1 lần lượt đạt nDCG@10 là 55,61% và 57,69%; split hash và số
đo trong cùng các cột lịch sử tái lập trong sai số 1e-12.

**Nhóm cần chú ý.** Bảng dùng mẫu chung B0/B2 ở K=10, ghi khoảng số người mỗi
split và Recall macro. Các nhóm có thể chồng lặp.

| Nhóm | Người mỗi split | Recall B0 | Recall B2 | Đủ 10 B2 |
|---|---:|---:|---:|---:|
| Degree 0 | 12–24 | 0,00% | 0,00% | 0,00% |
| Degree 1–5 | 334–349 | 56,36% | 61,60% | 99,59% |
| Degree 6–20 | 1.294–1.350 | 60,66% | 63,35% | 100,00% |
| Degree 21–100 | 1.657–1.689 | 42,56% | 43,93% | 100,00% |
| Degree 101+ | 313–326 | 25,13% | 25,26% | 100,00% |
| Dưới 10 ứng viên hai bước | 62–79 | 68,76% | 68,76% | 70,98% |
| Trên 500 ứng viên hai bước | 1.906–1.937 | 40,54% | 42,63% | 100,00% |
| B0 có ba bước trong top 10 | 45–56 | 96,58% | 96,58% | 99,62% |

B2/B3 không có nhóm đạt 100 người trong một split bị giảm trên 2 điểm phần
trăm Recall@10 hoặc coverage. Dù vậy, riêng B2 có 157–183 người mỗi split bị
giảm Recall@10 và 452–503 người tăng. Ở các hub, K=10 chỉ đủ chỗ cho một
phần nhỏ tập đáp án. Nhóm dưới 10 ứng viên hai bước mất toàn bộ coverage
đủ 10 nếu bỏ ba bước như B4. Xét năm split, ba bước của B0/B2/B3 chiếm
278 / 1.225 / 4.881 vị trí trong top 5/10/20 và khớp 8 / 16 / 28 cạnh ẩn.
B1 có cùng số vị trí với 2 / 5 / 9 lượt khớp vì các đích điểm 0 được xếp
theo UUID. Các lượt khớp đếm theo người, vị trí và split. Chúng có thể chứa
cùng một cạnh ở hai chiều hoặc ở nhiều split.

**Kiểm tra độc lập.** Trên SocioPatterns, nDCG@10 của B0 là 55,60%, B1
58,07%, B2/B3 58,39% và B4 56,75%. B2/B3 cải thiện 2,79 điểm phần trăm và
có cùng kết quả do mạng nhỏ hơn cap. B4 giảm độ phủ đủ 10 từ 58,34% xuống
16,91% và candidate recall từ 77,16% xuống 71,95%. Nhóm degree 0 có 2–6
người/split, nhóm 1–5 có 49–58, nhóm 6–20 có 8–15, các nhóm degree >20 và
trên 500 ứng viên đều trống. Ở top 10, B0/B2/B3 khớp 21 cạnh trên 852 lượt
hiện ba bước; B1 khớp 17. Kết quả này bổ sung bằng chứng về ba bước trong
mạng nhỏ; cohort một trường vẫn còn hẹp.

[Bảng CSV theo seed và K](2026-12-13-adamic-adar.csv) ·
[JSON tổng hợp, SD/min/max, manifest và cổng chất lượng](2026-12-13-adamic-adar.json) ·
[Biểu đồ nDCG@10](2026-12-13-adamic-adar.svg).

## Kiểm chứng runtime cô lập

**Tính đúng.** Bộ NumPy dùng Python 3.13.5, NumPy 2.5.4 và NetworkX 3.6.1.
Test độc lập đối chiếu điểm từng cặp với NetworkX và ví dụ tính tay. Test
Neo4j gọi GraphClient qua HTTP, kiểm tra tập ứng viên, thứ tự đầy đủ,
khoảng cách và điểm với sai số tuyệt đối 1e-10. Hai fixture gồm đồ thị giả
1.191 nút/2.931 cạnh và 70.588 cạnh train của SNAP seed 3101. Trường hợp
502 ứng viên hai bước phân biệt B2 và B3: B3 truy hồi được đích chỉ có một
cầu nối bậc 2 mà CN đã loại khỏi pool B2. Test còn kiểm tra tie UUID, cạnh
lặp và self-loop trong AA, block/pending hai chiều, quyền đích và cầu nối,
tài khoản suspended/deleted, cooldown, và các đột biến sau khi cache sẵn.
Test PostgreSQL/Redis kiểm tra session theo phiên bản, TTL, lease/revision,
publish với generation và token lock, giữ cache đối chứng để rollback.
Gateway dùng JWT, HTTP, Neo4j, Redis, Kafka và PostgreSQL thật trong test
riêng, có kiểm tra trạng thái chuẩn bị, sẵn sàng và bảo trì.

**Cách đo.** Cùng Docker Engine 29.10.1 trên Docker Desktop WSL2, 8 vCPU,
khoảng 7,68 GiB RAM, Node 24.13.0, Neo4j 5.26.33 Community, heap 256–512 MiB
và page cache 256 MiB; cùng giới hạn 3 s mỗi transaction, 5 s HTTP GraphClient,
10 s hạn refresh, khóa 15 s, lease PostgreSQL 30 s. Mỗi cặp đồ thị/tải/bản
có 5 warmup, 100 lần warm và 10 lần plan-cold, concurrency 1. Plan-cold xóa
query plan cache trước mỗi lần. Cache trang/OS vẫn có thể nóng. Mỗi lần
chạy có một truy vấn hai bước; nếu thiếu chỗ thì có thêm một truy vấn
ba bước. Số dưới đây đo tổng GraphClient qua HTTP, bao gồm đọc kết quả
và hai/ba bước quy định. Các cột là p50 / p95 tính bằng ms, 0 lỗi trên
1.320 lần/đồ thị. Mọi tập được đo trên cùng đầu vào của nhóm.

| SNAP train 3101 | Điều kiện | B0 | B2 | B3 |
|---|---|---:|---:|---:|
| Ít bạn (degree 2, 37 ứng viên hai bước) | Warm | 32,30 / 48,39 | 32,62 / 47,44 | 32,02 / 50,31 |
| Ít bạn | Plan-cold | 249,49 / 539,24 | 329,26 / 635,50 | 298,61 / 582,34 |
| Trung bình (20, 266) | Warm | 102,94 / 119,22 | 102,68 / 118,59 | 102,95 / 118,50 |
| Trung bình | Plan-cold | 275,82 / 381,83 | 297,50 / 370,96 | 288,75 / 336,37 |
| Hub (840, 930) | Warm | 267,07 / 388,12 | 239,14 / 312,39 | 238,52 / 299,62 |
| Hub | Plan-cold | 360,39 / 424,65 | 357,29 / 619,74 | 343,80 / 641,56 |
| Trên cap (23, 1.109) | Warm | 38,15 / 42,96 | 27,69 / 32,54 | 28,05 / 33,60 |
| Trên cap | Plan-cold | 115,77 / 144,03 | 137,89 / 196,10 | 123,97 / 153,14 |

Trên fixture giả, p95 warm từ 18,78–78,72 ms ở B0, 17,90–79,18 ms ở B2
và 19,64–73,85 ms ở B3. EXPLAIN dùng tìm nút viewer theo chỉ mục duy nhất.
B2 có bước Top theo CN trước khi gom theo cầu nối và đếm hàng xóm với
COUNT DISTINCT. B3 gom tất cả cặp hợp lệ trước Top theo AA. Truy vấn ba
bước vẫn cần mở rộng đường đi; ví dụ với tải trung bình trên SNAP, truy vấn
này là phần lớn thời gian. Kế hoạch riêng và thống kê theo hai/ba bước
được lưu trong các JSON hiệu năng.

**Đo lại plan-cold.** P95 của 10 mẫu là mẫu lớn nhất, vì vậy hai tải đã
vượt ngưỡng được đo lại trên cùng topology trong container cô lập mới,
30 mẫu/bản/tải và luân phiên thứ tự bản. Có 0 lỗi trên 180 lượt.

| Tải SNAP | B0 p50 / p95 ms | B2 p50 / p95 ms | B3 p50 / p95 ms | B2/B0 p95 | B3/B0 p95 |
|---|---:|---:|---:|---:|---:|
| Hub | 416,45 / 615,70 | 469,00 / 656,60 | 426,88 / 744,61 | 1,066× | 1,209× |
| Trên cap | 128,60 / 200,63 | 146,15 / 180,96 | 140,46 / 168,05 | 0,902× | 0,838× |

B2 đạt 1,2× ở lần đo lại, nhưng p95 B0 của hub cũng dịch từ 424,65 lên
615,70 ms. Giữ cả hai lần đo khi xét cổng: độ ổn định tải cold của B2
chưa được xác nhận. B3 vẫn vượt ngưỡng ở hub. Các p95 tuyệt đối nằm trong
timeout, kể cả hai lần đo lại; điều kiện tỷ lệ vẫn được áp dụng.

**HTTP thật qua Gateway**, fixture nhỏ có ba kết quả. Với mỗi bản có 100
lần cache sẵn sau 5 warmup, 10 cache miss, 10 lần đọc khi worker đã giữ
lock và 10 lần chờ hoàn tất refresh sau khi mở chốt trong test.
Concurrency 1, 0 lỗi. HTTP `preparing` chỉ xác nhận trạng thái. Thời gian
refresh dưới đây đo từ lúc cho GraphClient tiếp tục đến lúc publish Redis,
gồm Cypher thật, tách khỏi thời gian trả HTTP.

| Pha, p50 / p95 ms | B0 | B2 | B3 |
|---|---:|---:|---:|
| HTTP cache sẵn | 29,68 / 39,53 | 27,19 / 30,99 | 26,44 / 39,57 |
| HTTP cache miss | 11,23 / 13,72 | 11,12 / 14,86 | 11,06 / 12,62 |
| HTTP đang refresh | 10,82 / 12,32 | 11,09 / 13,74 | 10,73 / 11,40 |
| Refresh sau khi mở chốt | 15,93 / 35,62 | 14,14 / 30,32 | 12,46 / 25,01 |

Cổng HTTP cache sẵn 1,1× đạt trong fixture. Các bản dùng chung đường đọc
và hydration; bảng chỉ xác nhận giới hạn ở tải thử. Tải đồng thời, ổn định
queue dài hạn và độ trễ người dùng thật vẫn cần đo khi pilot. Các số trên
đến từ runtime, tách với kết quả chất lượng NumPy.

## Chọn cách dùng và đường quay lại

1. Dùng `aa_pool_v1` cho demo có kiểm soát sau khi đã hoàn tất refresh nền.
   B2 chọn tập hai bước bằng CN, tối đa 500, rồi sắp lại **sau giới hạn**
   bằng AA. Nhóm chỉ có ba bước đứng sau và giữ điểm số đường ba bước.
   B3 vẫn chọn được bằng `aa_retrieve_v1` để minh họa tác động của cap.
2. Nếu pilot, áp dụng cùng cấu hình cho toàn bộ replica của cohort thử.
   Đo thêm các lần cold sau restart, kiểm tra đồng thời và theo dõi timeout,
   tuổi hàng đợi, tỷ lệ `preparing` và lỗi cache/hydration so với B0. Xem lại
   cổng 1,2× với một quy trình cold có đủ mẫu và hạ tầng cố định trước khi
   đổi mặc định. Cache namespace tách theo bản, cùng generation/lock.
   Cursor cũ hết phạm vi khi chuyển bản; tải lại trang đầu.
3. Khi cần rollback, đặt `DISCOVERY_RECOMMENDATION_ALGORITHM=cn_v1` đồng
   nhất trên cohort thử rồi khởi động lại theo quy trình vận hành đã duyệt.
   Chỉ các container dùng một lần đã được chạy trong lượt này. Khóa cache
   thử nghiệm tự hết hạn theo TTL; PostgreSQL tiếp tục áp policy ở mọi bản.
4. Trước khi dùng rộng rãi, đưa vào backlog một thử nghiệm theo cohort với
   phân nhóm nhất quán theo người xem và thiết kế bảo mật dữ liệu. Đo
   impression thực sự hiển thị, gửi lời mời trên impression, chấp nhận
   trong cửa sổ thời gian trên số đã gửi, và dismiss trên impression.
   Đối chiếu theo phiên bản/vị trí, loại trùng impression, theo dõi quyền
   riêng tư, giảm độ phủ và backlog refresh. Lượt này chưa thêm thu thập.

Kiểm tra cuối đạt 13 test Python, 129 unit test UserService và build TypeScript
của `libs/common` và `user-service`. Lượt E2E cuối đạt 101 test, bỏ qua 9
test media cần endpoint Object Storage và 1 phép đo hiệu năng đã chạy ở
lượt riêng. Lượt Neo4j SNAP đo lại đạt 4/4 test, gồm trường hợp mọi đích
hai bước đều không hợp lệ. Các container kiểm thử đã được dọn. Kiểm tra
manifest, 273 dòng CSV tổng hợp, SVG và `git diff --check` đều đạt. Các bài
xác minh mobile và môi trường đang phục vụ ở ngoài đợt đo cục bộ này.
