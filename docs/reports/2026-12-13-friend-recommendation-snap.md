# Đánh giá đề xuất bạn bè bằng SNAP ego-Facebook

Ngày thực hiện: 13/12/2026. Phạm vi: đánh giá thuật toán ngoại tuyến trên dữ liệu quan hệ thực đã ẩn danh.

## Kết quả chính

Thuật toán LocCoc hiện tại có khả năng khôi phục quan hệ bị ẩn tốt hơn hai đối chứng ngẫu nhiên. Adamic–Adar cải thiện thứ hạng trên cùng tập ứng viên trong cả ba lần chia. Đây là bằng chứng để thử nghiệm tiếp; thuật toán phục vụ người dùng chưa được thay đổi.

![So sánh ba chỉ số tại K=10](2026-12-13-friend-recommendation-snap.svg)

| Phương pháp | Precision@10 | Recall@10 | nDCG@10 |
| --- | ---: | ---: | ---: |
| LocCoc hiện tại | 35.15% | 48.68% | 0.5561 |
| Ngẫu nhiên toàn bộ | 0.26% | 0.30% | 0.0031 |
| Ngẫu nhiên trong tập ứng viên | 2.01% | 2.29% | 0.0253 |
| Common Neighbors | 35.15% | 48.66% | 0.5560 |
| Jaccard | 33.03% | 42.52% | 0.4926 |
| Adamic–Adar | 36.03% | 50.61% | 0.5769 |

- LocCoc hiện tại tìm lại trung bình khoảng 3.52 quan hệ bị ẩn trong 10 đề xuất.
- Recall@10 = 48.68%: trung bình theo người dùng, top 10 chứa tỷ lệ này trong toàn bộ bạn bè bị ẩn của họ.
- HitRate@10 = 89.04%: tỷ lệ người dùng có ít nhất một quan hệ bị ẩn xuất hiện trong top 10.
- Recall của tập tối đa 500 ứng viên = 97.93%. Vì phần lớn đáp án đã vào tập ứng viên, có cơ sở ưu tiên cải thiện xếp hạng.
- Adamic–Adar tăng Precision@10 thêm 0.88 điểm phần trăm; Recall@10 thêm 1.93 điểm phần trăm. Không diễn giải thành tăng tỷ lệ chấp nhận lời mời.
- Common Neighbors gần bằng thuật toán hiện tại vì thứ tự hai bước cùng dùng số bạn chung; khác biệt nhỏ đến từ thứ tự ứng viên chỉ có đường ba bước.

## Dữ liệu và phương pháp

- Nguồn: [Stanford SNAP ego-Facebook](https://snap.stanford.edu/data/egonets-Facebook.html). Dùng danh sách cạnh kết hợp, không dùng thông tin hồ sơ.
- Đã kiểm tra đúng 4,039 nút và 88,234 cạnh vô hướng duy nhất; không có self-loop.
- Mỗi lần chia: 70.588 cạnh đầu vào và 17.646 cạnh giữ lại làm đáp án. Seeds cố định trước khi đo: 42, 2026, 2027.
- Mỗi cạnh đáp án bị loại ở cả hai chiều trước khi tạo ứng viên và tính điểm; không lấy mẫu âm để làm tăng điểm.
- Đánh giá toàn bộ người dùng có bạn bị ẩn, bao gồm người dùng có bậc đầu vào bằng 0. Những người không có đáp án giữ lại được đếm riêng, không đưa vào trung bình Recall.
- Mô phỏng quy tắc production: ưu tiên hai bước theo số bạn chung, chỉ bổ sung ba bước khi chưa đủ 500; xếp ba bước theo số đường đi. Tie-break bằng UUIDv5 cố định.
- Common Neighbors/Jaccard/Adamic–Adar xếp lại cùng tập tối đa 500 ứng viên. Ngẫu nhiên toàn bộ lấy từ mọi nút chưa kết bạn trong đồ thị đầu vào.
- Không tối ưu trọng số/ngưỡng trên tập đáp án. Trung bình trong mỗi seed là macro theo người dùng; kết quả cuối là trung bình đều của ba seed.
- Precision@K chia cho K, kể cả khi thiếu đề xuất. Recall@K chia cho toàn bộ bạn bị ẩn; nDCG@K dùng nhãn nhị phân và thứ hạng lý tưởng của toàn bộ đáp án.

## Độ ổn định giữa các lần chia

| Seed | Người được đánh giá | Bậc đầu vào = 0 | Precision@10 hiện tại | Recall@10 hiện tại | Recall@10 Adamic–Adar |
| --- | ---: | ---: | ---: | ---: | ---: |
| 42 | 3676 | 20 | 35.40% | 48.90% | 50.96% |
| 2026 | 3657 | 18 | 35.12% | 48.19% | 50.44% |
| 2027 | 3670 | 22 | 34.95% | 48.96% | 50.44% |

Độ lệch chuẩn mẫu giữa ba seed của Recall@10 hiện tại: 0.0043. Đây là biến thiên giữa các lần chia cùng đồ thị, không phải khoảng tin cậy hay bằng chứng ý nghĩa thống kê.

## Ảnh hưởng của số bạn đã biết

| Bậc trong đồ thị đầu vào | Số người trung bình/seed | Recall@10 hiện tại | nDCG@10 hiện tại |
| --- | ---: | ---: | ---: |
| 0 | 20.0 | 0.00% | 0.0000 |
| 1-5 | 342.7 | 56.93% | 0.4455 |
| 6-20 | 1309.0 | 60.24% | 0.5218 |
| 21-100 | 1678.0 | 42.95% | 0.5569 |
| 101+ | 318.0 | 25.59% | 0.8477 |

Người không còn bạn trong đồ thị đầu vào không nhận được đề xuất dựa trên đường kết nối. Ở người nhiều bạn, Recall@10 chịu giới hạn vì danh sách chỉ có 10 vị trí trong khi số đáp án có thể lớn; không dùng riêng Recall để kết luận chất lượng thứ hạng thấp.

## Giới hạn và điều kiện sử dụng

- Đây là khôi phục quan hệ trên ảnh chụp đồ thị, không phải dự đoán quan hệ tương lai hay mức độ hài lòng trên LocCoc.
- Quan hệ không được ghi nhận là chưa quan sát; chưa thể kết luận hai người không muốn kết bạn. Precision ở đây chỉ đếm cạnh giữ lại đã biết.
- SNAP được lấy mẫu theo ego-network, không đại diện ngẫu nhiên cho mạng người dùng Việt Nam hoặc LocCoc.
- Giả định tất cả nút đều active, có tên, cho phép được đề xuất; chưa đo block, privacy, pending request hay cooldown.
- Docker daemon không hoạt động trong lần thực hiện này. Chưa đối chiếu trực tiếp kết quả với Cypher trên Neo4j hoặc API Gateway. Bộ đo tái hiện thuật toán bằng NumPy, được kiểm tra với bộ đếm đường đi độc lập trên đồ thị nhỏ.
- Thời gian trong JSON là thời gian tính toàn bộ ranker bằng NumPy cục bộ; không phải độ trễ API/Neo4j.
- Trang SNAP cung cấp tải xuống và hướng dẫn trích dẫn nhưng không ghi giấy phép tái sử dụng rõ ràng. [Bản lưu Zenodo](https://zenodo.org/records/58186) ghi CC0 cho archive của bản lưu đó. Không suy rộng giấy phép này cho mọi tệp SNAP; chỉ giữ dữ liệu thô cục bộ cho benchmark, không đóng gói vào repository hoặc tạo tài khoản sản phẩm.

Trích dẫn: J. McAuley and J. Leskovec, *Learning to Discover Social Circles in Ego Networks*, NIPS 2012; J. Leskovec and A. Krevl, *SNAP Datasets: Stanford Large Network Dataset Collection*, 2014.

## Tái hiện và kiểm tra

Xác minh trong lần thực hiện 13/12/2026: 8 kiểm tra bộ đánh giá và 29 test discovery đều đạt; Ruff và kiểm tra diff sạch. Hai lần chạy đầy đủ ba seed cho cùng phân hoạch, chỉ số và kết quả theo nhóm bậc. Đã kiểm tra SHA-256 source, số dòng CSV, tổng số người theo nhóm và cấu trúc XML của biểu đồ.

```powershell
npm run test:evaluation:friends
npm run evaluate:friends -- --download
npm --prefix user-service test -- src/discovery
& ai-service/.venv/Scripts/python.exe evaluation/friend_recommendation/export_report.py
```

Lần chạy đầu tải archive; các lần sau bỏ `--download` để chạy hoàn toàn ngoại tuyến. Xem [hướng dẫn](../../evaluation/friend_recommendation/README.md) và [đặc tả](../specs/user/friend-recommendation-evaluation.md).

- [JSON kết quả tổng hợp](2026-12-13-friend-recommendation-snap.json): đủ ba seed, K=5/10/20, nhóm bậc, SHA-256 của dataset và source.
- [CSV kết quả tổng hợp](2026-12-13-friend-recommendation-snap.csv): trung bình, độ lệch chuẩn và min/max.
- CSV từng người, phân hoạch cạnh và ví dụ ẩn danh nằm trong `evaluation/results/snap-facebook/` (Git ignored).
- SHA-256 archive: `125e84db872eeba443d270c70315c256b0af43a502fcfe51f50621166ad035d7`; giá trị được ghi nhận từ tải HTTPS chính thức và pin trong CLI, không phải checksum có chữ ký của nhà phát hành.

Đề xuất tiếp theo: kiểm tra tương đương bằng Neo4j cô lập, xác minh Adamic–Adar trên một bộ dữ liệu độc lập, rồi mới cân nhắc thay thuật toán production. Chưa có bằng chứng cần tăng độ sâu đồ thị hoặc gọi Gemini cho đề xuất bạn bè.
