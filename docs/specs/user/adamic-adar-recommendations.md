# Đặc tả Adamic–Adar cho đề xuất bạn bè

Đăng ký ngày 2026-12-13 trước khi đo; sử dụng đặc tả này cùng
[ADR-026](../../adr/ADR-026-adamic-adar-recommendations.md) và [protocol lịch sử](friend-recommendation-evaluation.md).

## Điểm, điều kiện và phiên bản

Đồ thị degree là đồ thị vô hướng đơn tạo từ FRIEND trên các nút active,
không self-loop, mỗi hàng xóm chỉ tính một lần. Deleted được biểu diễn bằng
trạng thái không active. FRIEND theo invariant projection là quan hệ đã chấp
nhận; block gỡ FRIEND qua pair snapshot. Quy tắc block đối với viewer và
mutualVisibility cho cầu nối áp dụng lúc chọn đường, không xóa các hàng xóm
trong degree. Degree tính cả hàng xóm active không recommendable, chưa có
username hoặc không hiện bạn chung. Đích cần active, có username,
recommendable, không self, không bạn hiện tại, không pending hoặc block hai
chiều với viewer. Cầu nối cần active, mutualVisibility=true, không block với
viewer; recommendable và username của cầu nối không phải điều kiện. Cầu nối
hoặc target bị block với một đầu đường đã kết bạn không thể đồng tồn tại với
FRIEND tương ứng ở projection hợp lệ. PostgreSQL tái kiểm tra toàn bộ policy
đích, dismiss và cooldown; lý giải bạn chung qua intersection có kiểm tra
hai quan hệ, quyền của đích, trạng thái, tên và block. Điểm và degree không
đi ra API. Ảnh hưởng ranking gián tiếp có thể tồn tại tới lúc refresh hoặc TTL.

Đóng góp mỗi cầu nối riêng biệt là 1 / ln(degree), theo log tự nhiên. Tổng
trên mọi cầu nối là AA chuẩn của đồ thị degree; ranking LocCoc chỉ cộng tập
cầu nối hợp lệ theo viewer, vì vậy là biến thể lọc quyền riêng tư. Khi mọi
cầu nối đủ điều kiện, hai cách tính trùng nhau. Hai đầu đều active, phân biệt
và là hàng xóm của cầu nối, nên degree tối thiểu 2. Báo lỗi nếu vi phạm hoặc
điểm không hữu hạn. Cộng theo degree tăng dần để các đa tập degree giống
nhau hòa ổn định; điểm thực so với oracle với sai số tuyệt đối 1e-10. Phá hòa
UUID tăng dần. Các điểm nhóm hai và ba bước không được cộng/chấm chung.

| Bản | Tập và thứ tự |
| --- | --- |
| B0 `cn_v1` / `loccoc_current` | CN trước cap 500; bổ sung ba bước theo số đường, ưu tiên hai bước |
| B1 `adamic_adar` | Xếp AA trên toàn tập B0; 0 của nhóm ba bước hòa theo UUID |
| B2 `aa_pool_v1` | Chọn hai bước bằng CN rồi AA trong nhóm đã chọn; giữ nhóm ba bước B0 |
| B3 `aa_retrieve_v1` | Xếp toàn bộ hai bước theo AA trước cap; bổ sung ba bước như B0 nếu còn chỗ |
| B4 `aa_two_hop_v1` | B3 bỏ nhóm ba bước, chỉ đánh giá offline |

Trong Cypher, tính degree một lần trên mỗi cầu nối dùng trong lần truy vấn.
B2 giảm tập đích trước phép degree. B3 có thể phải giữ nhiều cặp cầu nối/đích
để tính đúng trước cap. Dùng cùng budget server 3 s, HTTP client 5 s, refresh
10 s, Redis lock 15 s, lease PostgreSQL 30 s, concurrency và TTL sẵn có.
B0 dùng cache/cursor lịch sử. AA dùng namespace theo thuật toán, vẫn chia sẻ
generation và lock người dùng; worker cũ không ghi lên khóa phiên bản AA.
Thay cấu hình đồng nhất giữa các replica vì queue/lease vẫn dùng chung.
Cursor được kiểm tra theo namespace khi cache sẵn sàng; sau khi đổi thuật toán
bắt đầu trang mới. Rollback bằng `DISCOVERY_RECOMMENDATION_ALGORITHM=cn_v1`,
không flush Redis. Kiểm tra generation và quyền sở hữu Redis lock khi publish.

## Protocol đã khóa trước khi chạy

Dùng SNAP ego-Facebook đã pin và các seed cũ 42, 2026, 2027 để tái hiện.
So sánh chính trên seed 3101–3105, 80/20 cạnh, cùng người/split cho mọi bản,
gồm người bị cô lập. Đồ thị thứ hai đã chọn trước khi đo là **SocioPatterns
HighSchool2013**, khảo sát tình bạn, chỉ giữ các đề cử hai chiều để tạo đồ thị
bạn bè vô hướng. Dùng tất cả các ID xuất hiện trong danh sách khảo sát và cùng
năm seed. Nếu không lấy được file hợp lệ, ghi rõ và tiếp tục với SNAP.
Dữ liệu độc lập về nguồn thu, một trường và có sai lệch tự báo cáo.
Điều khoản CC BY-NC-SA 3.0 và citation Mastrandrea, Fournet & Barrat (2015).
[SocioPatterns](https://sociopatterns.org/datasets/high-school-contact-and-friendship-networks/)
· [Bài nghiên cứu](https://doi.org/10.1371/journal.pone.0136497).

Macro theo user/split rồi mean không trọng số giữa split. K = 5, 10, 20.
Đếm nhóm degree 0, 1–5, 6–20, 21–100, 101+, dưới 10 và trên 500 ứng viên hai
bước, và nhóm có ít nhất một đề xuất ba bước ở top K của B0 (cùng mẫu paired);
cũng lưu số đề xuất/khớp ba bước theo bản và vị trí. Báo thống kê sample SD,
min/max, delta theo cặp và số tăng/giảm; không suy diễn các user/split độc
lập. Precision chia K cố định; Recall và IDCG dùng toàn bộ nhãn ẩn. Candidate
recall và số lượng tính trên pool thật của từng bản, global random lấy một
pool ngẫu nhiên tới 500 có cùng prefix top K. Không dùng cạnh ẩn để truy hồi
hoặc chọn tham số. Giữ kết quả chi tiết và dữ liệu trong thư mục Git ignored.

Cổng chất lượng SNAP đã đăng ký: tăng mean nDCG@10 ≥ 0,01 so với B0 và
nDCG@10 cao hơn B0 ở ≥4/5 split. Precision@10, Recall@10, candidate recall và
coverage đủ 10 giảm tối đa 0,5 điểm phần trăm mỗi chỉ số. Điều tra giảm hơn
2 điểm phần trăm về Recall@10 hoặc coverage trong nhóm ≥100 người/split.
Cổng hiệu năng: p95 truy vấn/tính ứng viên ≤1,2 lần B0 và trong budget; p95
HTTP cache sẵn ≤1,1 lần B0. Dùng ≥100 mẫu warm và ≥10 cold khi khả thi, theo
nhóm ít/trung bình/hub/trên cap, cùng hạ tầng và đồ thị. Tách HTTP preparing
khỏi refresh hoàn tất. Test công thức, policy, Cypher equivalence, cache,
rollback và khả năng tái lập là điều kiện bắt buộc. Giữ B0 nếu thiếu kết quả
hoặc trượt cổng.

Nguồn công thức [NetworkX](https://networkx.org/documentation/stable/reference/algorithms/generated/networkx.algorithms.link_prediction.adamic_adar_index.html)
và [Liben-Nowell & Kleinberg](https://www.cs.cornell.edu/home/kleinber/link-pred.pdf).
