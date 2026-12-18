# Kế hoạch kiểm chứng và cải thiện gợi ý bạn bè LocCoc

**Bản đề xuất ngày 16/12/2026 · Chưa triển khai.** Mục tiêu là quyết định có nên dùng B2 rộng hơn, xác định nhóm người dùng hưởng lợi và tìm nút thắt cần sửa trước. Số liệu ở phần 1 lấy từ các lần chạy đã lưu. Các mức tải, thời lượng và ngưỡng mới ở những phần sau là đề xuất để thống nhất trước khi đo.

## 1. Điểm xuất phát đã có số liệu

[Stanford SNAP ego-Facebook](https://snap.stanford.edu/data/egonets-Facebook.html) có 4.039 nút và 88.234 cạnh vô hướng. Báo cáo ngày 13/12 dùng năm lần chia với seed 3101–3105. Mỗi lần dùng 70.588 cạnh để tính gợi ý và giữ kín 17.646 cạnh để chấm điểm. Có 3.644–3.695 người có ít nhất một cạnh ẩn mỗi lần. Tính trung bình từng người rồi lấy trung bình năm lần chia.

| Chỉ số trên SNAP | B0 · số bạn chung | B2 · Adamic–Adar sau khi chọn tối đa 500 ứng viên | Chênh lệch, điểm % |
|---|---:|---:|---:|
| nDCG@10, ưu tiên kết quả đúng ở đầu danh sách | 55,53% | 57,71% | +2,18 |
| Precision@10, số vị trí khớp cạnh ẩn chia 10 | 34,83% | 35,78% | +0,95 |
| Recall@10, tỷ lệ cạnh ẩn tìm lại được | 48,64% | 50,73% | +2,09 |
| HitRate@10, người có ít nhất một kết quả khớp | 89,48% | 90,83% | +1,35 |
| Người có đủ 10 gợi ý | 99,45% | 99,45% | 0,00 |
| Recall của tập tối đa 500 ứng viên | 98,10% | 98,10% | 0,00 |

Nguồn gồm [báo cáo so sánh](../../reports/2026-12-13-adamic-adar.md) và [bảng theo seed](../../reports/2026-12-13-adamic-adar.csv). B2 tăng nDCG@10 ở cả 5 lần chia, từ +2,04 đến +2,35 điểm phần trăm. Tuy vậy, mỗi lần có 157–183 người giảm Recall@10. Năm lần chia dùng chung một mạng. Độ lệch chuẩn 0,28 điểm phần trăm của B2 mô tả biến động giữa các lần chia. Không dùng nó để suy ra khoảng tin cậy về người dùng LocCoc.

| Phép đo ngày 13/12 | Kết quả quan sát | Phạm vi áp dụng |
|---|---|---|
| Gateway B2, ẩn 14 ngày, cache sẵn, top 10 | 50/50 thành công, p50 38,33 ms, p95 72,98 ms | 55 hồ sơ, 202 quan hệ, một người xem, yêu cầu tuần tự |
| Neo4j, người có 840 bạn, xóa cache kế hoạch truy vấn | p95 B2/B0 lần đầu 619,74/424,65 ms, đo lại 656,60/615,70 ms | Tỷ lệ từ 1,46× xuống 1,07×. Cache dữ liệu có thể vẫn nóng |
| Tích hợp trên toàn đồ thị huấn luyện | Từng có truy vấn ba bước quá 3 giây. Lần đo riêng sau đó có 0 lỗi/180 mẫu trên ba phiên bản | Cần giữ cả lần lỗi khi đánh giá |
| Hành vi người dùng | Chưa có số đo chuyển đổi từ hiển thị đến kết bạn trong các báo cáo trên | Chưa thể dự báo tỷ lệ chấp nhận từ SNAP |

Xem [báo cáo thao tác qua Gateway](../../reports/2026-12-13-b2-snap-social.md) và [mốc chạy ứng dụng cục bộ](../../../PROJECT_CONTEXT.md#b2-snap-local-app-demo-2026-12-13). Mã nguồn mặc định là B0 `cn_v1`, cấu hình UserService cục bộ chọn B2 `aa_pool_v1`. Phải ghi lại phiên bản thực sự phục vụ từng phép đo. [Ứng dụng Flutter](../../../MobileApp/lib/features/users/data/user_api_client.dart) lấy 20 mục mỗi trang. Vì vậy cần đo cả 10 và 20 mục.

## 2. Đo lại để tìm nguyên nhân trước khi sửa thuật toán

### Bước 1 · Khóa điều kiện và tái lập kết quả

1. Lưu mã lần chạy, thời điểm, commit và mã băm phần mã chưa commit, phiên bản thư viện, cấu hình thuật toán, giới hạn ứng viên, thời hạn cache, ngưỡng trễ, CPU/RAM, phiên bản cơ sở dữ liệu. Kiểm tra SHA-256 của SNAP và từng tập cạnh theo [quy trình hiện có](friend-recommendation-evaluation.md).
2. Tái lập B0 và B2 với cùng người, cùng seed và K = 5, 10, 20. Loại cạnh ẩn ở cả hai chiều trước khi tính bậc, tìm đường và xếp hạng. Giữ cả người bị cô lập sau khi chia. Nếu khác kết quả cũ, giải thích sai lệch trước khi thử biến thể.
3. Ghi riêng từng nguyên nhân mất kết quả đúng trong top 10. Xét lần lượt không có đường hợp lệ, bị loại ở giới hạn 500, xếp dưới hạng 10, bị lọc theo trạng thái hiện hành, không hiển thị trên ứng dụng. Tách thử nghiệm thuần SNAP khỏi thử nghiệm có chính sách giả lập. Việc lọc đúng quyền là kết quả mong đợi.
4. Báo số người, trung bình, độ lệch chuẩn giữa các lần chia và số người tăng/giảm/không đổi theo nhóm 0, 1–5, 6–20, 21–100 và 101+ bạn. Tách thêm nhóm dưới 10 và trên 500 ứng viên hai bước. Với người có nhiều cạnh ẩn, báo cả số khớp tuyệt đối do top 10 chỉ có 10 chỗ.
5. Dùng các seed đã xem làm bộ kiểm tra hồi quy. Khi thử tham số mới, tách riêng dữ liệu phát triển và kiểm tra cuối trước khi chọn tham số. Dùng lại SocioPatterns để kiểm tra trên mạng nhỏ. Khi có lịch sử LocCoc hợp lệ, dựng đồ thị tại thời điểm T và chấm bằng quan hệ mới được chấp nhận trong 14 ngày tiếp theo. Chỉ dùng thông tin có tại T. Ghi rõ thiên lệch do thuật toán cũ quyết định ai từng được nhìn thấy.

### Bước 2 · So khớp trên hệ thống LocCoc chạy thật trong môi trường cô lập

Dùng Flutter → Gateway có xác thực → UserService với PostgreSQL, Neo4j, Redis và Kafka. Chỉ đưa cạnh huấn luyện vào hệ thống thử. Nhãn kiểm tra ở ngoài các dịch vụ. Tài khoản giả lập tách khỏi tài khoản sản phẩm.

| Kịch bản | Cách thực hiện và tiêu chí |
|---|---|
| Tái lập ca nhỏ | Dùng 55 hồ sơ và 202 quan hệ. Kiểm tra 48 kết quả của `demo_004`, hạng đầu `demo_044` ở B2 và chiều ngược lại. Đối chiếu đủ 16 trạng thái đã lưu. |
| Toàn đồ thị | Dùng 4.039 hồ sơ và 70.588 cạnh của seed 3101. So danh sách Neo4j với Python cho mọi người xem. So API sau lọc với danh sách kỳ vọng và kiểm tra ứng dụng trên mẫu đại diện từng nhóm. Yêu cầu khớp ID, thứ tự, khoảng cách và điểm nội bộ sai số tối đa 10⁻¹⁰. |
| Quyền riêng tư và thời gian | Kiểm tra hai chiều khi chặn, có lời mời chờ, đã kết bạn, tắt gợi ý, ẩn bạn chung hoặc khóa tài khoản. Kiểm tra ngay trước, tại và sau khi hết hạn ẩn 14 ngày, hủy mời 7 ngày, từ chối hoặc hủy bạn 30 ngày. Ẩn lặp giữ nguyên hạn. |
| Dữ liệu thay đổi giữa hai trang | Làm nóng cache, mở trang một, thay đổi quyền hoặc quan hệ rồi đọc tiếp bằng cursor cũ. Không lộ hồ sơ hay thông tin bạn chung bị cấm, không lặp ID. Kiểm tra cursor hết hạn và đổi phiên bản xếp hạng. |
| Sự cố và phục hồi | Giả lập Redis gián đoạn, Neo4j quá hạn, Kafka trễ hoặc lặp sự kiện, worker dừng giữa lần làm mới. Đối chiếu trạng thái với [quy trình vận hành](smart-discovery-operations.md), đo thời gian phục hồi và xác nhận dữ liệu cũ không ghi đè dữ liệu mới. Thử quay về B0. |

Lưu bằng chứng cho mỗi sai lệch gồm bước tái hiện, kết quả kỳ vọng, thực tế, phiên bản và tầng đầu tiên phát sinh khác biệt. Dừng mở rộng nếu có một trường hợp lộ dữ liệu hoặc hiển thị đối tượng bị cấm.

### Bước 3 · Đo tải và trải nghiệm trên thiết bị

- Đo cùng đầu vào, luân phiên B0/B2, tối thiểu ba đợt độc lập. Bắt đầu với 1, 10, 25, 50 phiên đồng thời trên môi trường cô lập. Mỗi mức làm nóng 2 phút, đo 10 phút. Chạy bền 60 phút ở mức tải mục tiêu sau khi có số liệu lưu lượng. Phân biệt nhiều người xem với nhiều yêu cầu cho cùng một người.
- Tách cache sẵn, cache hết hạn, nhiều lượt cùng chờ làm mới và lần đầu lập kế hoạch truy vấn. Lấy ít nhất 100 mẫu mỗi phiên bản và nhóm cho phép đo truy vấn lạnh. Chỉ dùng p99 để ra quyết định khi có đủ mẫu, đề xuất từ 1.000 yêu cầu mỗi ô đo. Giữ số lỗi và timeout trong báo cáo.
- Đo p50/p95/p99 của API và thời gian từ lúc mở tab đến khi **thẻ đầu tiên hiện trên màn hình**. Đếm riêng `ready`, `preparing`, `maintenance`, `cold_start`, phiên bỏ cuộc và thời gian từ `preparing` đến `ready`. HTTP 200 trả về `preparing` chưa phải lượt hiển thị thành công.
- Ghi yêu cầu/giây, giới hạn tốc độ HTTP 429, lỗi 5xx, timeout, CPU/RAM, tỷ lệ trúng cache, tuổi hàng đợi, độ trễ đồng bộ và thời gian truy vấn hai/ba bước. Xác định mức tải cao nhất đạt tiêu chí. Không thử tải phá ngưỡng trên hệ thống phục vụ người dùng.

## 3. Thứ tự nâng cấp đề xuất

| Ưu tiên | Bằng chứng và giả thuyết cần kiểm tra | Phép thử quyết định |
|---|---|---|
| 1. Giảm chi phí truy vấn ba bước | Đã có timeout. Bỏ hẳn ba bước làm tỷ lệ đủ 10 giảm 1,335 điểm phần trăm. | So B2 với phương án lấy đủ cho trang đầu rồi bổ sung phần còn lại khi cần. Chỉ giữ nếu giảm thời gian chờ, bảo toàn thứ tự, độ phủ sau lọc và phân trang. |
| 2. Cải thiện nhóm ít kết nối | Người không có bạn không có đường hai bước. Nhóm dưới 10 ứng viên hai bước chỉ đạt 70,98% đủ 10. | Với 0 bạn, thử hướng dẫn tìm bạn theo username và đo thời gian đến kết bạn đầu tiên. Với 1–5 bạn, kiểm tra riêng lợi ích ba bước và tỷ lệ ẩn. |
| 3. Tối ưu xếp hạng | B2 đã tìm được 98,10% cạnh ẩn trong tập ứng viên. B3 chỉ hơn B2 0,014 điểm phần trăm nDCG@10. | Giữ cố định tập ứng viên, thử từng thay đổi thứ hạng so với B2. Chỉ mở rộng truy hồi nếu phân tích lỗi cho thấy giới hạn 500 là nguyên nhân đáng kể ở một nhóm. |

Mỗi thí nghiệm thay đổi một yếu tố. B0 là đối chứng cho quyết định chuyển sang B2. Mọi cải tiến tiếp theo phải so trực tiếp với B2.

## 4. Kiểm chứng với người dùng thực

Chỉ thực hiện ở giai đoạn được duyệt triển khai. Nếu chưa có đủ người dùng, báo kết quả kỹ thuật và ghi rõ hiệu quả hành vi còn thiếu bằng chứng.

1. **Kiểm tra đo lường.** Ghi nhận khi thẻ thực sự xuất hiện, vị trí, phiên bản, mã lượt hiển thị, gửi lời mời từ gợi ý, chấp nhận, ẩn, từ chối, chặn, hủy bạn. Dùng mã giả danh, khử trùng lặp khi cuộn lại hoặc gửi lại sự kiện. Ghép lời mời bằng mã yêu cầu phía máy chủ. Loại tài khoản demo và lời mời từ tìm kiếm. Chỉ xuất báo cáo tổng hợp.
2. **Chạy song song không đổi giao diện.** Tính thử phiên bản mới trên một mẫu lưu lượng giới hạn, tách cache và giới hạn tài nguyên. So thứ hạng, vi phạm quyền, chi phí và độ trễ. Bước này chỉ đo vận hành. Kiểm tra A/A với cùng thuật toán ở cả hai nhóm để phát hiện sai lệch phân nhóm và thất thoát sự kiện.
3. **Thử nghiệm A/B.** Phân nhóm ổn định trước khi trả kết quả cho người đủ điều kiện mở tab lần đầu, cân bằng theo số bạn. Đo riêng nhóm chưa có bạn. Khởi đầu với 5% người đủ điều kiện, tăng dần khi an toàn. Trong mẫu thử chia đều B0 và B2. Nếu ảnh hưởng qua lại giữa hai nhóm lớn, cân nhắc chia theo cộng đồng và tính lại cỡ mẫu theo cụm.
4. **Chỉ số chính.** Trên 1.000 người đã phân nhóm, đếm số người có ít nhất một lời mời gửi từ gợi ý trong 7 ngày đầu và được chấp nhận trong 7 ngày kể từ lúc gửi. Mỗi người tính một lần, kể cả người không tải được danh sách vẫn thuộc mẫu số. Chờ đủ 14 ngày sau người cuối vào thử nghiệm.
5. **Chỉ số giải thích.** Báo riêng lượt gửi trên 1.000 cặp người xem–ứng viên đã hiển thị duy nhất, tỷ lệ chấp nhận trên lời mời đã đủ 7 ngày, lượt ẩn và chặn trên 1.000 cặp, tỷ lệ hủy bạn trong 7 ngày sau chấp nhận. Chỉ chốt chỉ số hủy bạn khi đủ thời gian quan sát.
6. **Độ tin cậy.** Dùng tỷ lệ nền thực tế để tính trước cỡ mẫu cho mức cải thiện nhỏ nhất có ý nghĩa với sản phẩm, mức ý nghĩa 5% hai phía và lực kiểm định 80%. Báo tử số, mẫu số, chênh lệch tuyệt đối và khoảng tin cậy 95% theo đơn vị phân nhóm. Chốt trước thời điểm phân tích, ngưỡng tác hại và quy tắc dừng. Không kết luận thắng khi thiếu mẫu.

## 5. Tiêu chí quyết định và đầu ra

| Hạng mục | Điều kiện để đi tiếp |
|---|---|
| Chất lượng B2 so với B0 | Theo [đặc tả đã đăng ký](adamic-adar-recommendations.md), nDCG@10 tăng ít nhất 1 điểm phần trăm và thắng ít nhất 4/5 lần chia. Precision@10, Recall@10, Recall ứng viên và độ phủ đủ 10 không giảm quá 0,5 điểm phần trăm mỗi chỉ số. Điều tra nhóm từ 100 người giảm trên 2 điểm về Recall@10 hoặc độ phủ. |
| Tính đúng | Không có vi phạm quyền, không sai khác thứ tự chưa giải thích, vượt qua kiểm tra phục hồi và quay lui. |
| Hiệu năng | Giữ ngưỡng p95 truy vấn ≤ 1,2× B0 và p95 API khi cache sẵn ≤ 1,1× B0 cho cùng nhóm tải, đồng thời trong hạn xử lý. Đề xuất yêu cầu đạt cả ba đợt ở tải mục tiêu. Chốt thêm thời gian hiển thị tuyệt đối và tỷ lệ lỗi cho phép sau đo nền, trước khi thử phiên bản mới. |
| Hiệu quả sản phẩm | Đề xuất chỉ mở rộng khi cận dưới khoảng tin cậy 95% của chênh lệch chỉ số chính lớn hơn 0, mức tăng quan sát đạt mục tiêu đã chốt và các chỉ số bảo vệ không vượt giới hạn. Nếu thiếu bằng chứng, giữ phiên bản đang phục vụ và ghi rõ nguyên nhân. |

**Bộ hồ sơ sau mỗi đợt** gồm báo cáo Markdown tóm tắt quyết định, CSV từng cấu hình và nhóm, JSON chứa tham số tái lập, bảng sai lệch theo tầng cùng bằng chứng từ API và ứng dụng thử nghiệm. Mỗi dòng số liệu phải có nguồn, ngày đo, cỡ mẫu, đơn vị, phiên bản đối chứng, kết quả, chênh lệch, ngưỡng và trạng thái đạt / chưa đạt / chưa đủ dữ liệu. Không đưa khóa truy cập, định danh thật hay bản ghi hành vi cá nhân vào Git.

**Thứ tự thực hiện sau phê duyệt** là tái lập số liệu và kiểm tra 55 hồ sơ trước, sau đó chạy toàn đồ thị, đo tải, chọn một cải tiến rồi kiểm tra lại. Chỉ chuyển sang thử nghiệm có người dùng khi các điều kiện kỹ thuật đạt. Có thể tái sử dụng [bộ đánh giá và hướng dẫn chạy](../../../evaluation/friend_recommendation/README.md).

## Đợt 16/12/2026 · Kiểm chứng trước khi triển khai rộng

Khóa B0/B2 theo quy trình ngày 13/12. Đối chiếu toàn bộ hàng theo seed, nhóm và K với CSV cũ, kiểm tra mã băm của cả hai phần dữ liệu. Ghi thêm số lần khớp theo vị trí và chênh lệch ghép cặp. Không chọn trọng số trên các cạnh ẩn.

Sau báo cáo offline, kiểm thử cô lập [phương án gom đường ba bước](../../adr/ADR-029-discovery-three-hop.md) trên seed 3101. Đo cùng người xem ít bạn và trung bình có dùng ba bước trước và sau thay đổi, 5 lần làm nóng, 100 mẫu warm cho mỗi bản, đo riêng p50/p95 từng bước. Yêu cầu đúng thứ tự và điểm, không lỗi trong phép đo và p95 ba bước giảm ở cả hai tải. Kiểm tra thêm hub và trên 500 ứng viên để xác nhận không gọi ba bước khi đủ. Đo Gateway trên mạng 55 hồ sơ với trang 10 và 20. Tách kết quả phòng thử nghiệm khỏi kiểm thử tải dài và A/B người dùng thật.

Kiểm thử Flutter bằng đồng hồ giả lập. Khi trang đầu rỗng và ở trạng thái `preparing`, đọc lại sau lần lượt 2, 4 và 8 giây. Dừng khi đã có kết quả, lỗi, hết số lần chờ, màn hình không hoạt động hoặc phiên thay đổi. Kiểm tra nút thử lại vẫn hoạt động và không có yêu cầu trùng lặp.

Đợt bổ sung sau khi p95 HTTP vượt ngưỡng. Kiểm tra dữ liệu bạn chung theo trang bằng một câu lệnh PostgreSQL. Phải khớp truy vấn chi tiết về thứ tự, 3 mẫu đầu, cursor, số đếm, trạng thái ẩn và thiếu dữ liệu. Loại hồ sơ nếu quyền hoặc quan hệ vừa thay đổi. Đo lại trên cùng cổng thử nội bộ cố định suốt mỗi lượt, 50 mẫu tuần tự mỗi cỡ trang sau 5 lần làm nóng và 100 mẫu mỗi mức đồng thời 10/25/50. So trước và sau theo từng bản, giữ ngưỡng B2/B0 ban đầu.
