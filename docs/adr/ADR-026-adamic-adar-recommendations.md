# ADR-026 — Adamic–Adar trong refresh đề xuất bạn bè

Ngày 2026-12-13. Trạng thái: chấp nhận thử nghiệm có thể chọn bằng cấu hình.

## Hiện trạng

GraphClient dùng số bạn chung riêng biệt cho hai bước, bổ sung ba bước theo số
đường đi chỉ khi chưa đủ 500, và phá hòa bằng UUID. Benchmark lịch sử
`adamic_adar` xếp lại tập B0, kể cả điểm 0 của nhóm ba bước. Ba seed cũ dùng cùng
SNAP ego-Facebook và đo khôi phục cạnh, chưa đo hành vi gửi hay chấp nhận lời mời.
Thư mục `.agents/rules/` và `.agents/skills/` vắng trên đĩa. Giữ bản đánh giá cũ
và kết quả của lượt trước để tái lập.

## Quyết định

B0 vẫn là mặc định nếu chưa qua toàn bộ cổng ở đặc tả đã đăng ký. Thử B2
trên tập B0 và B3 chọn top 500 sau AA. Cả hai dùng ba bước với điểm đếm
đường đi của B0, qua các bước refresh, freshness và PostgreSQL hydration
hiện hành. Quyết định chọn bản thử nghiệm dựa trên số đo, ưu tiên B2 nếu
chất lượng B2/B3 tương đương. Không materialize degree, đổi API hay replay dữ
liệu sản phẩm. Tách cache và phạm vi cursor cho mỗi phiên bản AA, giữ đường
quay lại B0. Xem [đặc tả](../specs/user/adamic-adar-recommendations.md).

## Kết quả

- [x] Khóa protocol, dataset và tiêu chí trước khi xem kết quả mới.
- [x] Thêm thuật toán, config, version cache/cursor và test policy.
- [x] Chạy đối chứng trên các split, kiểm tra NetworkX, Neo4j, HTTP và hiệu năng.
- [x] Ghi manifest, số liệu, quyết định, hướng dẫn chạy và rollback.

Chọn B2 cho pilot và giữ B0 mặc định. nDCG@10 của B2 tăng 2,178 điểm phần
trăm so với B0 trên SNAP. Phần chênh của B3 so với B2 là 0,014 điểm phần
trăm. Độ trễ plan-cold ở hub và tải trên cap vượt ngưỡng trong lần đầu của
B2, rồi đạt khi đo lại. Xem [báo cáo](../reports/2026-12-13-adamic-adar.md)
để đối chiếu cả hai lần đo.
