# LocCoc · Tìm ảnh bằng câu tiếng Việt tự nhiên trên MS COCO

Ngày 15/12/2026 · [Bộ truy vấn](../../evaluation/image_search/coco_queries.tsv) · [Kết quả CLIP](2026-12-15-coco-clip.json) · [Kết quả Gemini và Gateway](2026-12-15-coco-gemini.json) · [Cách chạy lại](../../evaluation/image_search/README.md)

**Đề xuất giữ hybrid, ưu tiên thử xếp lại theo từng vật thể và hiển thị trước 5 ảnh.** Trên kho con Gemini, hybrid tìm đủ 12 cặp câu–ảnh đúng trong năm vị trí đầu, song vẫn trả ảnh cho 3/3 câu không có đáp án. Ngưỡng RRF cũ loại cả 7/7 câu có đáp án. Bằng chứng hiện tại ủng hộ việc thử tăng hạng khi mô tả xác nhận đủ vật thể. Cần thêm dữ liệu trước khi dùng mô tả để loại ảnh.

## Gemini và đường tìm kiếm của ứng dụng

Thu vector thật bằng Gemini Embedding 2, 768 chiều, cấu hình `gemini2-d768-imgv1-queryv1`. Gemini Flash-Lite sinh mô tả và dịch câu. Mười câu tự sinh cho kho con có 7 câu có đáp án, 3 câu trống. Cố định câu trước khi gọi Gemini. Dùng cùng vector đã thu cho các lượt phát lại qua Nest Gateway → Post → AI Python → Qdrant với PostgreSQL và Redis thử nghiệm. Yêu cầu `POST /moments/search` đặt `requireSemantic=true`, giới hạn 10. Mỗi cấu hình Gateway chạy 4 lượt mỗi câu, **120/120 HTTP 200 hybrid**, thứ tự ổn định. Chấm một lần cho mỗi câu. Đây là phép đo API với dữ liệu thử và mô phỏng danh tính.

| Phương pháp | Đường đo | Top-1 | P@3 | Recall@10 | nDCG@10 | Trả ảnh sai / 3 | Rỗng sai / 7 |
|---|---|---:|---:|---:|---:|---:|---:|
| B · Hybrid hiện tại | Gateway | 6/7 | 0,476 | 1,000 | 0,926 | 3 | 0 |
| C · B + mô tả, trọng số 1 | Gateway | 6/7 | 0,476 | 1,000 | 0,926 | 3 | 0 |
| C + ngưỡng RRF ngày 14/12 | Gateway | 0/7 | 0,000 | 0,000 | 0,000 | 0 | 7 |
| A · Câu Việt trực tiếp | Phát lại cosine | 6/7 | 0,524 | 0,952 | 0,933 | 3 | 0 |
| D2 · Hạng tốt nhất giữa A và B + nhãn | Phát lại | 5/7 | 0,476 | 1,000 | 0,895 | 3 | 0 |
| Ưu tiên ảnh đủ nhãn | Thăm dò trên top 10 B | 6/7 | 0,524 | 1,000 | 0,940 | 3 | 0 |
| Chỉ giữ ảnh đủ nhãn | Thăm dò trên top 10 B | 6/7 | 0,381 | 0,690 | 0,726 | 0 | 1 |

**Vì sao C cho cùng kết quả với B.** Cả 20 ảnh đã có mô tả nhưng 0/10 câu khớp nhánh mô tả. Caption, thẻ và địa điểm đều trống. `VisualSearch` tra bí danh trên toàn câu, sau đó bộ khớp văn bản cần tìm đủ các từ theo thứ tự. Cụm “Tìm giúp mình mấy tấm có cún với” không khớp nhãn `dog`. Khi chỉ có vector, điểm RRF cao nhất là 1/61. Ngưỡng 0,016393442622950824 đã khóa trên album trước cao hơn giá trị này ở độ chính xác double. Mọi ảnh trong kho đều đã có mô tả nên tất cả đều bị lọc. Thay trọng số của nguồn không có kết quả cũng không thay đổi thứ hạng. [Bộ khớp nhãn](../../post-service/src/main/java/com/loccoc/post_service/service/VisualSearch.java) · [Gộp điểm](../../post-service/src/main/java/com/loccoc/post_service/service/MomentService.java) · [Cấu hình đã khóa](2026-12-14-image-gemini.json)

### Các ca phân biệt phương pháp

| Câu tự sinh | Kết quả quan sát |
|---|---|
| “Mình nhớ có tấm chụp một con voi” | B đưa hươu cao cổ 25 lên đầu, voi 61 đứng thứ hai. A đưa 61 lên đầu. Gemini mô tả ảnh 61 bằng nhãn chung `animal`, nên lọc bắt buộc `elephant` làm mất ảnh đúng. |
| “Xe tải và ô tô con cùng xuất hiện trong hình nào?” | B đặt ba ảnh đúng 71, 94, 64 ở hạng 1, 4, 5. Khi ưu tiên ảnh đủ nhãn, 94 và 71 lên hai hạng đầu. Lọc cứng chỉ còn 94. A xếp ảnh chó 42 đầu tiên. |
| “Tìm ảnh có cả xe đạp lẫn chó” | B đưa ảnh 74 có cả hai vật lên đầu. Hai vị trí tiếp theo là ảnh 86 và 42, thiếu ít nhất một vật theo nhãn. |
| “Có ảnh nào thấy mèo không nhỉ?” | Kho 20 ảnh không có mèo. B đưa chó 42 lên đầu và trả đủ 10 ảnh. |
| “Tấm nào có cả người và máy bay vậy?” | B ưu tiên ảnh 81 chỉ có nhãn máy bay. Cosine 0,6212 cao hơn điểm 0,6153 của đáp án đúng đứng đầu cho câu tìm cún. Một ngưỡng cosine chung sẽ khó phân biệt hai trường hợp này. |

Thử nghiệm ưu tiên nhãn trích danh từ từ câu tiếng Việt, đối chiếu với `subjects`, `objects`, `categories` dự đoán, đưa ảnh khớp đủ lên trước và giữ thứ tự tương đối trong mỗi nhóm. P@3 tăng do có thêm **một** cặp đúng. Lọc cứng giữ 8/12 cặp đúng. Điểm Recall@10 trong bảng là trung bình theo câu, còn 8/12 là tổng theo cặp. Mẫu nhỏ, từ điển thiết kế theo miền thử và các ảnh đều có mô tả. Chưa đủ cơ sở bật mặc định.

### Độ trễ và chi phí lượt gọi

| Công đoạn | Số mẫu | p50, ms | p95, ms |
|---|---:|---:|---:|
| Gemini tạo vector ảnh | 20 | 1.417 | 1.667 |
| Gemini mô tả ảnh | 20 | 2.784 | 4.496 |
| Gemini dịch rồi tạo vector, gồm dự phòng | 10 | 2.419 | 3.352 |
| Gemini tạo vector câu gốc | 10 | 805 | 933 |
| Gateway B, phát lại sau lượt đầu | 30 | 30,7 | 78,1 |
| Gateway C, phát lại sau lượt đầu | 30 | 35,8 | 58,0 |
| Gateway C có ngưỡng, phát lại sau lượt đầu | 30 | 37,1 | 59,7 |

Dịch quá thời gian ở 4/10 câu gồm cún, hươu cao cổ, máy bay và mèo. B dùng câu gốc ở cả bốn ca. Chỉ 6 câu thực sự so được hai đường ngôn ngữ khác nhau. Các p95 nhỏ mẫu mang tính mô tả. Gateway đo trên máy cục bộ với vector lưu sẵn, thời gian Gemini đo riêng tại AI service. Redis ghi nhận 70/100 lượt trong ngày UTC, gồm 20 ảnh, 20 mô tả, 10 lượt dịch và 20 embedding câu. Chưa đo chi phí tiền tệ.

## Dữ liệu và cách chấm

Dùng COCO128 do Ultralytics đóng gói từ COCO train2017. Ghép ảnh và nhãn bằng ID. Tệp tải về có 128 JPEG, nhưng ảnh 250 và 508 thiếu tệp nhãn, còn nhãn 656 và 659 thiếu ảnh. Chỉ dùng **126 cặp hợp lệ**. Kho con Gemini gồm 20 ID nhỏ nhất, dùng JPEG gốc, caption trống. Dấu SHA-256 toàn bộ tệp được kiểm trước mỗi lần chạy. [Bài báo MS COCO](https://arxiv.org/abs/1405.0312) · [COCO128](https://docs.ultralytics.com/datasets/detect/coco128/) · [Tệp đã dùng](https://github.com/ultralytics/assets/releases/download/v0.0.0/coco128.zip)

Tự soạn **144 câu tiếng Việt cho 72 ý định**. Mỗi ý định có hai cách diễn đạt, một có dấu và một viết lại không dấu. Có 24 ý định một đối tượng, 24 ý định yêu cầu hai đối tượng cùng ảnh và 24 ý định không có đáp án. Trong nhóm cuối có 8 lớp vắng hẳn và 16 cặp không đồng xuất hiện. Giữ các cách diễn đạt cùng tập, chia theo hàm băm trong từng nhóm thành 18 ý định huấn luyện, 18 hiệu chỉnh và 36 kiểm thử. Tập kiểm thử có 24 ý định có đáp án và 12 ý định trống. Mỗi ý định có một phiếu sau khi lấy trung bình hai câu.

Một ảnh đúng khi nhãn COCO chứa đủ các lớp được hỏi. Vật nhỏ ở hậu cảnh vẫn được tính. “Không có” được hiểu theo nhãn phát hiện vật thể của kho đang xét. Cách chấm này không xác minh hành động, quan hệ không gian, chủ thể chính hay vật chưa được gán nhãn. Ví dụ “Tấm nào có cả người và máy bay vậy?” có đáp án 542 trong kho 126 ảnh và không có đáp án trong kho 20 ảnh. Hai phép đo dùng chung một phần ảnh và ý định, không cộng dồn thành mẫu độc lập.

Top-1 và Hit@5 đo tỷ lệ có ảnh đúng ở hạng đầu và trong năm hạng đầu. P@3 chia cho ba kể cả khi ít kết quả. Recall@10 chia cho tổng ảnh đúng trong kho. nDCG@10 dùng độ liên quan nhị phân, giảm trọng số theo logarit của thứ hạng. Các điểm này tính trên ý định có đáp án. Đo riêng tỷ lệ trả ảnh khi không có đáp án và tỷ lệ trả rỗng khi có đáp án. Bất kỳ ảnh nào được trả cho một ý định trống đều tính là lỗi.

## CLIP trên 126 ảnh

Dùng CLIP ViT-B/32 ONNX lượng tử hóa có sẵn trong dự án, cắt giữa ảnh 224 × 224, cosine và ngân sách 50 ứng viên. A và hai biến thể từ điển nhận nguyên câu tự sinh. B dùng cụm tiếng Anh do người thiết kế phép thử cung cấp, chẳng hạn `a photo of person and giraffe`. Đây là đối chứng khi đã biết đúng ý định. Các phương pháp dựa vào B cũng được cấp thông tin này. Điểm B không đo chất lượng dịch tự động. [Mô hình đã ghim phiên bản](https://huggingface.co/Xenova/clip-vit-base-patch32/tree/6b7c523703ae26e39be4b03774966f8571c7f523)

| Cấu hình | Top-1 | Hit@5 | P@3 | R@10 | nDCG@10 | Bao phủ top 50 | Trả ảnh sai / 12 | Rỗng sai / 24 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| A · Câu tiếng Việt | 4,2% | 22,9% | 0,056 | 0,083 | 0,066 | 46,0% | 12 | 0 |
| B · Cụm tiếng Anh tham chiếu | 54,2% | 91,7% | 0,458 | 0,704 | 0,580 | 90,0% | 12 | 0 |
| D2 · Chọn hạng tốt hơn của A và B | 33,3% | 77,1% | 0,250 | 0,612 | 0,431 | 85,5% | 12 | 0 |
| AND · Kết hợp điểm toàn câu và vật yếu nhất | 50,0% | 91,7% | 0,486 | 0,668 | 0,567 | 90,0% | 12 | 0 |
| LR · Hồi quy logistic | 50,0% | 91,7% | 0,486 | 0,668 | 0,570 | 90,0% | 12 | 0 |
| LR + ngưỡng từ chối cả câu | 50,0% | 87,5% | 0,472 | 0,654 | 0,557 | 90,0% | 11 | 3 |
| Từ điển bỏ dấu, thăm dò | 35,4% | 83,3% | 0,333 | 0,625 | 0,479 | 88,1% | 12 | 0 |
| Từ điển ưu tiên dấu, thăm dò | 45,8% | 87,5% | 0,389 | 0,630 | 0,515 | 84,1% | 12 | 0 |

**Câu có hai vật là điểm yếu.** Ở B, Top-1 giảm từ 10/12 xuống 3/12, nDCG@10 giảm từ 0,764 xuống 0,397. Độ bao phủ top 50 vẫn là 88,9% cho hai vật. Khi tìm “người và voi”, ảnh đúng 61 xếp thứ 8. Với “người và hươu cao cổ”, ảnh đúng 136 xếp thứ 3. Chỉ tăng số ứng viên chưa giải quyết được việc ưu tiên ảnh khớp một phần.

D2 chỉ thử phần gộp vector. Chênh lệch nDCG@10 so với B là −0,149 với khoảng bootstrap ghép cặp 95% [−0,195, −0,106], lấy lại mẫu 10.000 lần theo 24 ý định dương trên cùng kho. AND lấy trung bình điểm chuẩn hóa toàn câu và điểm chuẩn hóa thấp nhất trong các vật. LR dùng lại bộ huấn luyện trong dự án với ba đặc trưng gồm cosine toàn câu, cosine chuẩn hóa và điểm vật thấp nhất. Cả hai xếp lại top 50 của B. Chênh lệch tương ứng là −0,013 [−0,053, +0,018] và −0,011 [−0,047, +0,019]. Khoảng này chỉ phản ánh biến thiên theo ý định.

Ngưỡng LR 0,12794 tối ưu trung bình nDCG, tỷ lệ từ chối đúng và tỷ lệ giữ được kết quả trên validation. Tỷ lệ trả ảnh sai tăng từ 50% trên validation lên 91,7% trên test. Ngưỡng chỉ chặn đúng cặp mèo và máy bay, đồng thời làm mất ba ý định có đáp án gồm người với ba lô, xe đạp hoặc voi.

Hai biến thể từ điển được thử thêm sau khi xem kết quả ban đầu. Khi bỏ dấu, “cho” trong “Cho mình xem ảnh có máy bay nhé” bị hiểu là “chó”, còn “với” có thể bị hiểu thành “voi”. Ưu tiên khớp có dấu và yêu cầu thêm ngữ cảnh cho từ mơ hồ giúp tăng Top-1 trên bộ này. Nhánh mới chỉ đạt nDCG 0,447 cho cách viết không dấu và 0,583 cho câu có dấu. Hai nhóm khác nhau cả cách diễn đạt, nên khoảng cách này gồm nhiều yếu tố. Cần kiểm chứng từ điển trên câu độc lập.

## Phương án nâng cấp theo thứ tự ưu tiên

1. **Giảm ảnh nhiễu trên màn hình đầu.** Thử hiển thị 5 ảnh kèm “Xem thêm”, giữ danh sách sâu để người dùng mở rộng. Trên 10 câu Gemini, top 5 chứa 12/50 vị trí đúng, top 10 có 12/100. Cắt xuống 3 chỉ giữ 10/12 cặp đúng. Giới hạn hiển thị vẫn cần cơ chế nhận biết câu vô đáp án.
2. **Xếp lại theo từng vật.** Sau khi tách bộ lọc thời gian, giữ nguyên câu gốc và trích các vật bắt buộc theo cụm có dấu. Thử tăng hạng ảnh được xác nhận đủ vật trong top 50. Dùng mô tả lúc lập chỉ mục, lưu riêng vật chính và vật nền. Khi nhãn quá chung hoặc chưa có mô tả, giữ thứ hạng vector. Ghi tỷ lệ trích đúng ý, độ phủ nhãn và số ca tụt hạng. Tránh gọi thêm mô hình cho từng ảnh khi tìm.
3. **Tách quyết định trả rỗng khỏi điểm gộp hạng.** Hiệu chỉnh trên tập riêng theo số vật, bằng chứng đủ vật, độ chênh cosine, tình trạng dịch và độ phủ chỉ mục. Ưu tiên mẫu âm khó có đúng một trong hai vật. Giữ trạng thái dịch vụ không khả dụng riêng với kết quả tìm kiếm trống. Chỉ cân nhắc bỏ dịch cho một nhóm câu sau khi đối chứng câu gốc và bản dịch thành công trên nhiều album.
4. **Điều kiện đề xuất trước khi triển khai.** Dùng một tập COCO val2017 độc lập và album được phép thử, có ảnh thiếu mô tả, caption tự nhiên và nhiều chủ thể. Tách theo album và ý định, khóa ngưỡng trước khi đo. Đặt mục tiêu thử nghiệm tăng nDCG@10 cho câu hai vật ít nhất 0,03, giảm trả ảnh sai còn tối đa 20%, rỗng sai tối đa 5%, Recall@10 giảm tối đa 0,02 và p95 toàn tuyến tăng tối đa 10% so với hybrid cùng tập. Các mốc này là đề xuất để quyết định triển khai.

## Kiểm tra tái lập

7/7 kiểm tra Python đạt. Bộ tích hợp tạm hoàn tất kiểm tra Redis, Gateway, backfill và 14/14 ca Java được chọn. JAR sẵn có thiếu thuộc tính khởi chạy, nên Maven đóng gói lại bản sao mã Post trong `logs/coco-gemini/post-build`. Kiểm tra độc lập xác nhận cả 10 danh sách B qua Gateway trùng thứ tự cosine tính lại. JSON có ID ảnh, đáp án, thứ hạng, tín hiệu nguồn, các lượt đo và cấu hình. [Mã chấm điểm](../../evaluation/image_search/coco_eval.py) · [Mã thu tín hiệu](../../evaluation/image_search/collect_coco.py)
