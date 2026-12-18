# LocCoc · Xếp hạng lại theo đối tượng trên COCO val2017

Ngày 15/12/2026 · [Dữ liệu từng câu](2026-12-15-coco-val2017.json) · [Đặc tả](../specs/moments/object-reranking.md) · [Cách tái lập](../../evaluation/image_search/README.md)

**Bản mới đưa ảnh đúng lên đầu cho thêm 5/50 câu có đáp án.** Bốn câu trong số này yêu cầu hai vật cùng xuất hiện. Cả hai bản vẫn trả ảnh cho 22/22 câu không có đáp án. Độ trễ p95 của Gateway tăng 30,75 ms ở lượt phát lại với đủ mô tả.

## Kết quả

| Chỉ số | Trước | Sau, 80/160 mô tả | Sau, 160/160 mô tả | Chênh lệch khi đủ mô tả |
|---|---:|---:|---:|---:|
| Top-1 | 76% (38/50) | 80% (40/50) | 86% (43/50) | +10 điểm % |
| Hit@5 | 88% | 92% | 96% | +8 điểm % |
| Precision@3 | 56% | 60% | 66% | +10 điểm % |
| Recall@5 | 57,8% | 62,7% | 66,9% | +9,1 điểm % |
| Recall@10 | 71,3% | 73,5% | 76,1% | +4,8 điểm % |
| nDCG@10 | 0,674 | 0,717 | 0,766 | +0,092 |
| Bao phủ top 50 | 86,1% | 86,1% | 86,1% | 0 |
| Trả ảnh khi vô đáp án | 22/22 | 22/22 | 22/22 | 0 |
| Trả rỗng sai | 0/50 | 0/50 | 0/50 | 0 |
| p50 Gateway, ms | 30,08 | 32,35 | 33,40 | +3,32 |
| p95 Gateway, ms | 55,28 | 57,13 | 86,03 | +30,75 |

Sau khi có đủ mô tả, nDCG@10 tăng ở 21 câu, giữ nguyên ở 28 câu và giảm ở 1 câu. Khoảng tin cậy 95% cho mức tăng trung bình là **[+0,051, +0,139]**. Khi chỉ có một nửa số mô tả, mức tăng là +0,043 với khoảng [+0,014, +0,080]. Ở cấu hình này, Top-1 riêng nhóm một vật giảm từ 25/29 xuống 24/29. Đây là một cách chọn 80 ảnh xen kẽ theo ID, nên mức cải thiện khi thiếu nhãn còn phụ thuộc vào ảnh nào được mô tả.

| Phân nhóm có đáp án | Số câu | Top-1 trước → sau | nDCG@10 trước → sau |
|---|---:|---:|---:|
| Một vật | 29 | 86,2% → 89,7% | 0,668 → 0,743 |
| Hai vật | 21 | 61,9% → 81,0% | 0,682 → 0,797 |
| Có dấu | 28 | 89,3% → 92,9% | 0,756 → 0,819 |
| Không dấu | 22 | 59,1% → 77,3% | 0,569 → 0,698 |

Mức tăng nDCG@10 cho hai vật là +0,115 với khoảng 95% [+0,040, +0,203]. Hai nhóm có dấu và không dấu có nội dung khác nhau, nên điểm giữa hai nhóm không đo riêng tác động của dấu.

## Trường hợp cụ thể

| Câu hỏi | Thay đổi |
|---|---|
| “Tìm giúp mình mấy tấm có cún với” | Ảnh 7386 từ hạng 10 lên 1 nhờ chủ thể `dog`. |
| “tim ho tam co xe hoi lan xe tai” | Ảnh 6723 có cả `car` và `truck` từ hạng 38 lên 1. Hai ảnh đúng khác nằm ngoài tập 50 nên không được xếp lại. |
| “cho xem hinh xe dap va xe hoi cung xuat hien” | Hai ảnh đúng từ hạng 4 và 5 lên hạng 1 và 2. |
| “Kiếm giúp ảnh tàu hỏa với” | Ảnh 6040 có nhãn dự đoán `tram` tụt từ hạng 4 xuống 5. Ảnh 14226 được tăng hạng do mô tả có cụm “tàu hỏa”, trong khi COCO không gán lớp tàu hỏa cho ảnh chụp bên trong toa. nDCG@10 giảm từ 0,982 xuống 0,967. |

## Phạm vi kiểm chứng

864/864 lượt thành công qua Nest Gateway, Post, AI Python, Qdrant và PostgreSQL trong môi trường tạm. Phát lại vector Gemini đã thu, dùng tài khoản thử được mô phỏng. Mỗi cấu hình chạy 72 câu × 4 lượt. Đã đối chiếu hạng gốc với cosine và tập ID của cả ba cấu hình, kiểm tra đủ 50 ảnh mỗi danh sách và thứ tự ổn định giữa các lượt. Mỗi câu chỉ đóng góp một lần cho chất lượng. p50 và p95 lấy 216 lượt sau vòng đầu cho từng cấu hình. Thời gian gọi Gemini được đo riêng. Ba bản chạy tuần tự trên localhost, nên cần đo thêm với tải tương đương ứng dụng trước khi suy rộng p95.

Mức tăng chất lượng cho hai vật vượt mốc thử +0,03 trong [đề xuất trước](2026-12-15-coco-search.md). Tỷ lệ trả ảnh sai 100% vẫn vượt mục tiêu 20%. p95 chưa có số đo toàn tuyến với Gemini trực tiếp. Ưu tiên tiếp theo là tách quyết định trả rỗng khỏi bước xếp hạng và đo chi phí đọc nhãn dưới tải.

## Thiết kế đối chứng

Lấy 160 ID đầu theo thứ tự số trong 4.952 tệp nhãn val2017 của gói Ultralytics. Dùng ảnh gốc từ kho COCO, kiểm tra SHA-256 và ID không trùng kho train2017 đã đo trước. Đây là mẫu của tập validation. Nhãn công bố chỉ phục vụ chấm điểm. Kho thử không có caption, thẻ hay địa điểm để tách phần đóng góp của mô tả ảnh. [COCO 2017](https://docs.ultralytics.com/datasets/detect/coco/) · [Tệp nhãn](https://github.com/ultralytics/assets/releases/download/v0.0.0/coco2017labels.zip)

Dùng lại 72 ý định, xen kẽ 36 câu có dấu và 36 câu khác không dấu. Ảnh đúng phải có đủ các lớp đối tượng được hỏi trong cùng ảnh. Tính lại đáp án trên kho mới có 29 câu một vật, 21 câu hai vật và 22 câu không có đáp án. Có 256 cặp câu–ảnh đúng. Ảnh độc lập với kho trước, còn từ vựng và ý định đã được biết khi thiết kế bộ tách từ. Điểm không đo khả năng hiểu câu ngoài từ điển, hành động, số lượng hay quan hệ không gian. [Bộ câu hỏi](../../evaluation/image_search/coco_queries.tsv)

## Tín hiệu và bộ tách đối tượng

Gemini Embedding 2 xuất 768 chiều. Gemini Flash-Lite mô tả 160 ảnh và dịch truy vấn. Có 26/72 lượt dịch quá hạn hoặc gặp giới hạn tốc độ, nên AI service tạo vector từ câu gốc. Mọi cấu hình phát lại cùng 72 vector truy vấn. Thời gian trung vị và p95 của bước tạo vector truy vấn là 1.641 và 3.108 ms. Với mô tả ảnh, hai số tương ứng là 2.760 và 8.198 ms cho lần gọi thành công, chưa tính chờ thử lại.

Redis tăng từ 70 lên 546 lượt ngày và từ 421 lên 897 lượt tháng. Chênh lệch 476 gồm 160 embedding ảnh, 170 lượt mô tả tính cả lần phải thử lại và 146 lượt dành cho truy vấn. Mức 610 lượt/ngày và 210 mô tả/ngày được áp dụng trong tiến trình thu dữ liệu. Tiến trình đã kết thúc. Hạn mức mặc định 100 lượt/ngày của app dùng chung bộ đếm đã vượt ngưỡng đến khi đổi ngày UTC. Còn 103 lượt theo giới hạn tháng 1.000 tại thời điểm đo.

Chạy trực tiếp lớp Java trong bản Post mới. Bộ tách khớp chính xác tập đối tượng ở 69/72 câu (95,8%), gồm 36/36 câu có dấu và 33/36 câu không dấu. Ba câu bị thiếu vật thể gồm “tim hinh co ca to lan sup lo xanh” (bỏ sót tô), “tim tam co nguoi voi cho trong cung khung” (bỏ sót chó) và “bo xuat hien trong tam nao nhi” (bỏ sót bò). Giữ nguyên các lỗi này khi chấm. [ObjectQuery](../../post-service/src/main/java/com/loccoc/post_service/service/ObjectQuery.java)

## Cách xếp hạng

Bản gốc dùng hybrid với trọng số nhánh tra toàn mô tả và ngưỡng RRF bằng 0. Bản mới lấy tối đa 50 ứng viên hợp lệ sau khi gộp hạng. Mỗi ảnh được tăng 0,20/61 điểm cho câu một vật hoặc 0,45/61 điểm cho câu nhiều vật khi có bằng chứng về toàn bộ đối tượng đã nhận diện. Bằng chứng lấy từ nhãn vật chính, vật nền, nhóm, câu mô tả và metadata của chính ảnh. Ứng viên thiếu bằng chứng giữ điểm nền. Đóng băng công thức trước khi so sánh. [ObjectReranker](../../post-service/src/main/java/com/loccoc/post_service/service/ObjectReranker.java)

Top-1 và Hit@5 là tỷ lệ câu có ảnh đúng ở đầu và trong năm vị trí đầu. P@3 dùng ba vị trí cố định. Recall@10 tính theo số ảnh đúng trong toàn kho, có thể thấp hơn 100% ngay cả khi mười ảnh đầu đều đúng. nDCG@10 dùng nhãn nhị phân và giảm trọng số theo logarit thứ hạng. Lấy trung bình trên 50 ý định có đáp án. Chấm riêng lỗi trả ảnh cho 22 ý định trống và lỗi trả rỗng cho 50 ý định có ảnh. Khoảng tin cậy 95% lấy mẫu lại 10.000 lần theo cặp ý định, giữ nguyên kho ảnh.
