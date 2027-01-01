# Phân tích ViHSD và dữ liệu bổ sung cho kiểm duyệt LocCoc

**Trong train có nội dung, cứ 12,39 mẫu CLEAN mới có một mẫu OFFENSIVE.** Lô bổ sung v1 giảm tỷ lệ này xuống 8,32. OFFENSIVE vẫn là lớp nhỏ nhất. Cần đánh giá riêng lượng vi phạm lọt và lượng bình luận sạch bị giữ khi thử mô hình mới.

[CSV bổ sung v1](../../ai-service/data/loccoc_moderation_train_v1.csv) · [Notebook Colab](../../ai-service/notebooks/visobert_vihsd_colab.ipynb) · [ViHSD của UIT NLP](https://huggingface.co/datasets/uitnlp/vihsd) · [Luu và cộng sự, 2021](https://arxiv.org/pdf/2103.11528)

## 1. Mức mất cân bằng

Đếm trực tiếp các dòng CSV của revision `88e81b36ca376867640dad9df295e0f7d499ab80`, kể cả hai dòng rỗng. Validation tương ứng với `dev.csv`.

| Tập | CLEAN (0) | OFFENSIVE (1) | HATE (2) | Tổng |
|---|---:|---:|---:|---:|
| Train | 19.886 (82,69%) | 1.606 (6,68%) | 2.556 (10,63%) | 24.048 |
| Validation | 2.190 (81,96%) | 212 (7,93%) | 270 (10,10%) | 2.672 |
| Test | 5.548 (83,05%) | 444 (6,65%) | 688 (10,30%) | 6.680 |
| Tổng | 27.624 (82,71%) | 2.262 (6,77%) | 3.514 (10,52%) | 33.400 |

Nếu luôn chọn CLEAN, accuracy test đạt 83,05% trong khi Macro-F1 chỉ đạt 30,25% và recall cả hai lớp vi phạm bằng 0. Bài báo gốc ghi nhận m-BERT cased đạt 86,88% accuracy và 62,69% Macro-F1. Tác giả chỉ ra lỗi OFFENSIVE → CLEAN, nhất là với từ lóng và lối viết biến âm. [Bảng 4 và mục 5.3](https://arxiv.org/pdf/2103.11528#page=8)

ViSoBERT của LocCoc ở giới hạn 128 token đạt 85,40% accuracy và 59,94% Macro-F1 trên cùng tập test gốc. Khi lấy nhãn có xác suất lớn nhất, 221/444 OFFENSIVE (49,77%) và 342/688 HATE (49,71%) thành CLEAN. Khi áp dụng ngưỡng hiển thị auto-v1, 136/1.132 mẫu vi phạm lọt mặc định và 1.981/5.548 mẫu sạch bị giữ. Tỷ lệ lớp, độ nhất quán nhãn, tiền xử lý và ngưỡng đều có thể ảnh hưởng kết quả. [Đánh giá của dự án](../specs/comment-moderation-v3.md#vihsd-test-sau-khi-chốt-cấu-hình)

## 2. Văn bản rỗng, mã hóa và trùng lặp

Ba tệp đọc được bằng UTF-8 nghiêm ngặt, có đủ hai cột `free_text,label_id`. Hai bản ghi train rỗng sau khi bỏ khoảng trắng ở hai đầu thuộc CLEAN và OFFENSIVE, ở vị trí 20.882 và 10.952 nếu tính tiêu đề là bản ghi 1. Dev và test đều có nội dung đầy đủ.

Không phát hiện ký tự thay thế U+FFFD, ký tự điều khiển C0/C1 bất thường hoặc chuỗi mà `ftfy.fix_encoding` đề xuất sửa. Có 754 dòng khác dạng chuẩn Unicode NFC, gồm 541 train, 72 dev và 141 test. Đây là khác biệt biểu diễn Unicode. Khi chuẩn hóa NFC, số văn bản khác nhau giảm từ 30.602 xuống 30.579. Kiểm tra tự động có thể bỏ qua các lỗi vẫn tạo thành văn bản Unicode hợp lệ.

Để đối chiếu với notebook, các số trùng bên dưới chỉ dùng `strip()`, giữ chữ hoa, dấu, emoji, khoảng trắng giữa câu và bỏ văn bản rỗng. Mỗi nội dung xuất hiện n lần đóng góp n−1 dòng lặp. Hàng tổng tính cả trùng xuyên tập.

| Phạm vi | Có nội dung | Nội dung khác nhau | Dòng lặp | Nội dung có nhiều nhãn |
|---|---:|---:|---:|---:|
| Train | 24.046 | 22.557 | 1.489 | 131 |
| Dev | 2.672 | 2.650 | 22 | 1 |
| Test | 6.680 | 6.576 | 104 | 6 |
| Toàn bộ | 33.398 | 30.602 | 2.796 | 240 |

Trong 240 nội dung có nhiều nhãn (538 dòng), 99 có CLEAN và HATE, 98 có CLEAN và OFFENSIVE, 38 có OFFENSIVE và HATE, 5 có cả ba. ViHSD chỉ lưu câu và nhãn nên rất khó xác định nguyên nhân cho từng trường hợp. Trước đợt gán nhãn lại, ưu tiên 131 trường hợp trong train. Tránh lấy nhãn dev/test để sửa train.

- Dev có 321/2.672 dòng trùng train. Còn 2.351 dòng dùng để chọn epoch và ngưỡng.
- Test có 797 dòng trùng train, 94 dòng trùng dev. Hợp hai nhóm là 878/6.680 (13,14%). Trong đó có 83 mẫu test mang nhãn chưa từng gắn cho cùng văn bản ở train/dev.
- Báo cáo cả 6.680 dòng để đối chiếu nghiên cứu và 5.802 dòng chưa xuất hiện trong train/dev để đo khả năng xử lý nội dung mới. Nhóm sau gồm 4.765 CLEAN, 399 OFFENSIVE và 638 HATE, vẫn có thể lặp nội bộ.

## 3. Độ dài bình luận

Thống kê trên 33.398 dòng có nội dung. Ký tự tính theo mã Unicode sau `strip()` trước NFC. Đơn vị cách trắng là các phần do `split()` tạo ra. Một từ ghép tiếng Việt có thể gồm nhiều phần. Token dùng tokenizer của checkpoint ViSoBERT `a11680d4`, gồm token đặc biệt, trước khi cắt. Phân vị lấy theo thứ hạng làm tròn lên.

| Phạm vi | Ký tự P50 / P95 | Đơn vị cách trắng P50 / P95 | Token P50 / P95 | Dòng trên 128 token |
|---|---:|---:|---:|---:|
| Train | 33 / 136 | 8 / 32 | 16 / 56 | 97 |
| Dev | 33 / 142 | 8 / 34 | 16 / 59 | 8 |
| Test | 33 / 141 | 8 / 33 | 16 / 59 | 35 |
| Toàn bộ | 33 / 137 | 8 / 32 | 16 / 57 | 140 |
| CLEAN | 31 / 117 | 8 / 27 | 15 / 49 | 67 |
| OFFENSIVE | 31 / 124 | 8 / 30 | 15 / 52 | 8 |
| HATE | 59 / 252 | 14 / 59 | 26 / 103 | 65 |

| Độ dài theo khoảng trắng | Số dòng | Tỷ lệ |
|---|---:|---:|
| 1–5 | 10.320 | 30,90% |
| 6–10 | 10.912 | 32,67% |
| 11–20 | 8.179 | 24,49% |
| 21–40 | 2.986 | 8,94% |
| 41–80 | 913 | 2,73% |
| Trên 80 | 88 | 0,26% |

Trung bình 48,92 ký tự và 11,50 đơn vị cách trắng. Dòng dài nhất đạt 20.816 ký tự. Bảy dòng vượt giới hạn 1.000 ký tự của API. Chỉ 0,42% toàn bộ bình luận vượt 128 token, nhưng nhóm HATE có 1,85% so với 0,24% ở CLEAN. Khi đánh giá cần theo dõi riêng HATE dài vì auto-v1 giữ câu bị cắt ở UNKNOWN.

## 4. Viết tắt, teencode và emoji

Đếm số lần xuất hiện trên cả ba tập, kể cả lặp trong một câu. Với từ, chuẩn hóa NFC và dùng `casefold()`, lấy chuỗi chữ hoặc số liền nhau. Các dạng dưới đây là những ví dụ phổ biến được chọn theo tần suất. Chữ đơn như k, m, t và chuỗi như lol có nhiều nghĩa.

| Nhóm | Dạng viết và số lượt |
|---|---|
| Viết tắt | ko 1.965 · k 1.347 · đc 917 · ng 407 · ad 396 · vs 350 · ae 320 · j 318 · dc 265 · cmt 251 |
| Teencode | z 118 · ak 112 · lun 107 · iu 102 · wa 71 · hk 66 · thui 59 · rùi 59 · cx 49 · mik 32 |
| Từ lóng, viết né và dạng đa nghĩa | vl 565 · đm 198 · lol 163 · cc 159 · vcl 128 · dm 119 · éo 79 · loz 51 · dell 37 |
| Emoji | 😂 1.658 · 🤣 1.427 · 🙂 341 · 😆 253 · ❤️ 248 · 😁 241 · ❤ 210 · 😌 185 · 😍 158 · 😅 152 |
| Mặt cười bằng ký tự | `:))` 1.840 · `:v` 857 · `:)))` 767 · `=))` 617 · `=)))` 373 · `:)` 369 · `:3` 272 |

Có 4.759 dòng (14,25%) chứa cụm ký tự có thuộc tính Unicode Extended_Pictographic, Regional_Indicator hoặc dấu keycap. Mỗi cụm hiển thị tính một lần, giữ riêng hai cách viết trái tim. Có 6.235 dòng (18,67%) khớp các mẫu mặt cười, gồm chuỗi ngoặc sau dấu hai chấm, chấm phẩy hoặc dấu bằng, cùng các dạng như `:3`, `:v`, `<3`. Hai nhóm có thể cùng xuất hiện.

Trong train, 419 bình luận có từ `vl`, gồm 285 CLEAN, 101 OFFENSIVE và 33 HATE. Trong 339 câu chứa `mày`, 119 là CLEAN. Vì vậy lô bổ sung có cả cuộc trò chuyện bạn bè, lời chê hợp lệ và lời bênh vực. Giữ nguyên văn bản khi đưa vào tokenizer để bảo toàn tín hiệu ngữ cảnh.

## 5. Lô tổng hợp LocCoc v1

Dùng nhãn theo [quy ước gốc ViHSD](https://arxiv.org/pdf/2103.11528#page=4). OFFENSIVE gồm lời thô tục hoặc xúc phạm chung, HATE gồm công kích nhắm vào cá nhân hoặc nhóm. CLEAN bổ sung các câu giao tiếp dễ bị hiểu nhầm. Các nhãn này là nhãn đề xuất do AI tạo. Lô v1 dùng phối hợp các tình huống soạn sẵn, biến thể cách nói, viết tắt, bỏ dấu, biểu cảm và câu viết riêng. Một số cấu trúc vẫn có thể lặp lại.

| Train | CLEAN | OFFENSIVE | HATE | Tổng |
|---|---:|---:|---:|---:|
| ViHSD sau bỏ rỗng | 19.885 (82,70%) | 1.605 (6,67%) | 2.556 (10,63%) | 24.046 |
| Phần bổ sung | 120 | 800 | 600 | 1.520 |
| Sau khi ghép | 20.005 (78,25%) | 2.405 (9,41%) | 3.156 (12,34%) | 25.566 |

Số mẫu OFFENSIVE tăng 49,84%, HATE tăng 23,47%. Tỷ lệ CLEAN/HATE giảm từ 7,78 xuống 6,34. Sau khi ghép, 33,26% số mẫu OFFENSIVE và 19,01% số mẫu HATE là tổng hợp. Ưu tiên kiểm chứng đợt này trước khi tăng tiếp số câu do AI tạo.

- **OFFENSIVE** tập trung vào chửi thề khi ứng dụng lỗi, mất ảnh, chê chất lượng sản phẩm, bực vì một sự kiện hoặc thất vọng trong sinh hoạt. Có dạng viết né và không dấu.
- **HATE** có công kích trực tiếp, hạ nhục người đăng, chế giễu ngoại hình, phủ nhận năng lực, mỉa mai và công kích cả nhóm. Cần rà soát kỹ các câu công kích gián tiếp và câu thiếu đối tượng khi đọc riêng.
- **CLEAN** có lời góp ý về ảnh, trích dẫn, can ngăn bắt nạt, cách xưng hô thân mật và từ đa nghĩa. Những câu trích lời xúc phạm để bảo vệ người khác được gán theo ý định của người viết.

**Kiểm tra trên CSV cuối** · 1.520 văn bản có nội dung, đúng NFC, đọc được bằng UTF-8 với BOM, nhãn 0/1/2 hợp lệ. Không có cặp trùng hoặc đạt 86/100 trở lên theo RapidFuzz `fuzz.ratio` trong lô và khi đối chiếu với ViHSD gốc. Khóa so khớp được tạo bằng cách chuyển thường, bỏ dấu tiếng Việt, đổi đ thành d, lấy các chuỗi a–z và 0–9 rồi nối bằng một khoảng trắng. Ngưỡng này chỉ đo mức giống ký tự. Các câu diễn đạt lại cùng một ý vẫn có thể tồn tại.

Trung vị độ dài theo khoảng trắng lần lượt là 10, 9, 14 cho CLEAN, OFFENSIVE, HATE. P95 tương ứng là 14, 13, 21. Cả lô dài tối đa 62 token. Nhóm HATE dài còn ít so với ViHSD gốc. Tất cả mẫu tổng hợp chỉ dùng trong train.

### Chạy thử checkpoint hiện tại trên các câu vừa tạo

Chạy cục bộ `ModerationModel.predict_batch` với checkpoint `a11680d4`, giới hạn 128 token. Mỗi hàng là nhãn do AI đề xuất, ba cột đầu là dự đoán xác suất cao nhất. Hai cột cuối cho biết quyết định của auto-v1 ở ngưỡng 0,99 / 0,90 / 0,90.

| Nhãn đề xuất | Đoán CLEAN | Đoán OFFENSIVE | Đoán HATE | Hiện mặc định | UNKNOWN |
|---|---:|---:|---:|---:|---:|
| CLEAN | 110 | 4 | 6 | 51 | 67 |
| OFFENSIVE | 231 | 552 | 17 | 24 | 503 |
| HATE | 345 | 71 | 184 | 51 | 458 |

Nhóm HATE → CLEAN có 345/600 trường hợp. Đây là nhóm nên được người gán nhãn độc lập xem lại đầu tiên, cùng với 10 câu CLEAN mà mô hình dự đoán có vi phạm. Chênh lệch có thể đến từ nhãn đề xuất, cách viết tổng hợp hoặc giới hạn của checkpoint. Kết quả trên dùng để chọn mẫu rà soát. Hiệu quả sau fine-tune cần đo trên dữ liệu độc lập.

### Chạy đối chứng trên Colab

1. Chạy [notebook](../../ai-service/notebooks/visobert_vihsd_colab.ipynb) với `USE_SYNTHETIC_V1 = False` để có mốc ViHSD gốc.
2. Ở phiên mới, tải [CSV v1](../../ai-service/data/loccoc_moderation_train_v1.csv) vào `/content/`, bật `USE_SYNTHETIC_V1` và chạy lại cùng seed và cấu hình. `LOCCOC_CSV` dành cho tập đánh giá độc lập có nhãn. Notebook xác minh SHA-256 của CSV v1 sau chuyển CRLF thành LF và lưu thông tin lô trong `experiment.json`.
3. So sánh hai lượt trên cùng 2.351 mẫu dev, 6.680 mẫu test đầy đủ và 5.802 mẫu test chưa gặp. Theo dõi Macro-F1, F1 từng lớp, OFFENSIVE → CLEAN, HATE → CLEAN, vi phạm lọt sau ngưỡng và CLEAN bị giữ. Với LocCoc, ưu tiên giảm vi phạm lọt mà vẫn duy trì lượng bình luận sạch được hiển thị. Xác minh trên bình luận thật được gán nhãn độc lập trước khi quyết định triển khai.

Đã chạy bước chuẩn bị dữ liệu với cả hai chế độ, kiểm tra bản LF, CRLF và trường hợp tệp bị sửa. Hồ sơ chưa có lượt huấn luyện đầy đủ với riêng v1 hoặc kết quả xác thực nhãn bởi người gán nhãn độc lập.

## Thử nghiệm từ epoch 2

[Colab 90% CLEAN](../../ai-service/notebooks/visobert_e2_clean90_colab.ipynb) · [CSV v2](../../ai-service/data/loccoc_moderation_train_v2.csv) · [Nhật ký sửa và cặp giữ lại](../../ai-service/data/loccoc_v1_review.csv)

### Mốc đối chiếu

Lượt gốc train trên 24.046 câu ViHSD và chọn epoch 2 trong 3 epoch theo Macro-F1 trên ViHSD dev. ZIP `loccoc-visobert-55132c767b.zip` chỉ chứa trọng số đã chọn và thông tin suy luận, thiếu trạng thái AdamW. Nhánh ViHSD tiếp theo khởi tạo lại AdamW từ epoch 2 rồi train các epoch 3–7. Cả hai lượt đặt `USE_SYNTHETIC_V1 = False`. Hậu tố `-from-e2-plus5-v1` là tên nhánh lưu trên Drive. Nguồn đối chiếu là báo cáo thực nghiệm LocCoc, `dev_90_phan_tram_7_epoch.csv` và `dev_p_clean_epoch2_vs_epoch6.csv` trong hồ sơ LocCoc_ViSoBERT.

| Dev cùng 1.714/1.904 CLEAN | Macro-F1 | Ngưỡng CLEAN | OFFENSIVE lọt | HATE lọt | Tổng lọt |
|---|---:|---:|---:|---:|---:|
| Epoch 2 | 67,50% | 0,8036720156669617 | 44/199 | 46/248 | 90/447 |
| Epoch 6 | 68,83% | 0,9772722721099854 | 58/199 | 50/248 | 108/447 |

Tái lập từ CSV xác suất của 2.351 câu. Chạy trực tiếp ZIP epoch 2 trên CPU cũng khớp cả ba số đếm. Có 8 câu bị cắt, gồm 2 CLEAN và 6 HATE. Mốc 90% là tỷ lệ hiển thị trên toàn bộ CLEAN thật. Để giảm đồng thời hai lớp so với epoch 2 cần tối đa 43 OFFENSIVE và 45 HATE. Epoch 1 và 4 từng lọt 42 HATE nhưng tổng lọt cao hơn epoch 2.

### Rà dữ liệu

Đã đọc toàn lô theo quy ước ở mục 5. V2 giữ 1.449 câu và sửa nội dung 42 OFFENSIVE, 29 HATE. Giữ nguyên nhãn và thứ tự 1.520 dòng. Mã mẫu tính từ 1 sau tiêu đề. Các sửa đổi làm rõ nghĩa khi bỏ dấu, phân biệt chê ảnh với hạ nhục người chụp và giảm các tình huống chỉ thay vài từ. Giữ nguyên các câu CLEAN trích lời để can ngăn, từ đa nghĩa như “cc” trong email và “lol” trong ngữ cảnh chơi game. Đây là lượt rà của AI, vẫn cần người gán nhãn độc lập.

| Kiểm tra RapidFuzz cùng cách chuẩn hóa mục 5 | v1 | v2 |
|---|---:|---:|
| Cặp trong lô đạt ít nhất 80/100 | 57 | 1 |
| Cặp với ViHSD train đạt ít nhất 80/100 | 6 | 6 |
| Cặp với dev hoặc test đạt ít nhất 80/100 | 0 | 0 |
| Câu có ít nhất một cụm 7 đơn vị liên tiếp trùng câu khác trong lô | 456 | 404 |

Cặp 470/1455 cùng nhắc tới nhóm chat. Một câu hỏi xin bản gốc, câu còn lại miệt thị cả nhóm. Giữ cả hai để mô hình thấy sự khác biệt về ý định. Sáu cặp với train là các câu ngắn dùng chung tiếng lóng, cao nhất 84,85/100. Điểm cao nhất với dev là 76,19 và test là 77,78. So khớp ký tự chưa loại trừ lặp ý. Hai bản đều dài tối đa 62 token. SHA-256 v2 sau đổi CRLF sang LF là `1f5026fad4ca927dcb8b41061762e4a185e509f397220d3e8a96d12241c58828`.

Chạy epoch 2 trên **v1 trước chỉnh sửa** ở ngưỡng dev 0,8036720156669617 cho 108/120 CLEAN hiện, 82/800 OFFENSIVE và 160/600 HATE lọt. Có 8 CLEAN bị argmax dự đoán vi phạm, 170 OFFENSIVE và 260 HATE bị argmax dự đoán CLEAN. Các số này phục vụ rà dữ liệu. Bảng so sánh checkpoint bên dưới dùng kết quả E2 chạy lại trên ViHSD dev, test và unseen cùng với các checkpoint mới. V2 giữ nguyên 1.449 câu v1 và toàn bộ v2 đã vào train của nhánh v2/v3, nên đo checkpoint mới trên bản gộp hoặc chấm trên v1 sẽ có mẫu đã học.

### Thiết kế và đọc kết quả

- Giữ v1 để đối chiếu. Rà câu theo ý định và đối tượng bị công kích, sửa câu mơ hồ và giảm lặp mẫu trong bản riêng. Không dùng dự đoán mô hình làm nhãn. Không lấy câu dev/test để viết lại dữ liệu.
- Mặc định train tiếp từ trọng số epoch 2 với AdamW mới. Mỗi epoch dùng 24.046 dòng ViHSD và thêm 1.520 câu v2. Chạy 1.598 bước mỗi epoch, 5 epoch. Lịch sử dùng 1.503 bước mỗi epoch. Bật `RUN_CONTROL` nếu cần đánh giá với cùng ngân sách cập nhật. Đối chứng dùng cùng trọng số, seed và optimizer, đồng thời lấy lại ngẫu nhiên 1.520 dòng ViHSD train khác nhau trong mỗi epoch.
- Đặt ngưỡng theo xác suất CLEAN cao thứ 1.714 trong các câu CLEAN thật không bị cắt trên dev. Mẫu số vẫn là 1.904. Giữ UNKNOWN khi cắt. Chỉ xếp hạng các checkpoint hiện đúng 1.714 CLEAN, không phá hòa bằng nhãn thật. Ưu tiên tổng lọt thấp, sau đó HATE thấp, rồi epoch sớm. Báo riêng từng lớp so với epoch 2 và đối chứng. Không dùng test để chọn.

Chạy GPU trên Colab với ZIP gốc và CSV v2 trong `/content/` hoặc `MyDrive/models/`. Cũng có thể dùng `loccoc-e2-clean90-input.zip` chứa hai tệp này ở cấp gốc. Cấp quyền đọc ViHSD qua Colab Secrets `HF_TOKEN`. Có thể chạy lại cùng RUN để tiếp tục. Dùng `reports.zip` trong thư mục RUN trên Drive.

- `dev90.csv` ghi bảy mốc cũ và kết quả mới. Xem `comparable`, `delta_offensive`, `delta_hate` và `both_lower`. Khi bật `RUN_CONTROL`, `matched_steps.csv` đối chiếu từng epoch cùng số bước.
- `locked.json` lưu model và ngưỡng trước khi đọc nội dung test. `holdout.csv` ghi tỷ lệ thực đạt trên test và unseen với ngưỡng khóa. Nếu CLEAN giảm, cần đọc kèm mức giảm này khi đánh giá lượng vi phạm lọt.
- `paired.csv` tách số lỗi đã chặn và số lỗi mới trên cùng câu. Dev đã dùng để chọn model. Chưa có kết quả train v2 trên GPU hoặc đánh giá độc lập bằng bình luận LocCoc thật.

### Cấu hình lượt ViHSD + v2/v3

Gộp 1.520 câu của lô đầu đã rà ở v2 với 3.000 câu mới ở v3. Tập bổ sung có 420 CLEAN, 2.300 OFFENSIVE và 1.800 HATE. Giữ 110 cặp đối chiếu của v3 trong cùng tập train. ViHSD train và LocCoc có tổng cộng 28.566 câu mỗi epoch, tương ứng 1.786 bước với batch 16. Dùng cùng checkpoint epoch 2 và cùng các tập đánh giá đã ghim, tiếp tục trong 5 epoch với AdamW mới.

CSV gộp có 4.520 khóa văn bản duy nhất sau chuẩn hóa. Trong lô có 51 cặp đạt ít nhất 86/100, tất cả đều thuộc các cặp đối chiếu đã ghi nhận. Độ giống cao nhất so với ViHSD train, dev và test lần lượt là 84,85, 76,19 và 77,78 theo RapidFuzz `fuzz.ratio`.

[Notebook cho bản gộp](../../ai-service/notebooks/visobert_e2_v2v3_clean90_colab.ipynb) đọc ZIP `loccoc-e2-v2v3-clean90-input.zip` trong `MyDrive/models/`. ZIP chứa checkpoint xuất từ epoch 2 và [CSV gộp](../../ai-service/data/loccoc_moderation_train_v2_v3.csv) đã ghim SHA-256. Lưu checkpoint và `reports.zip` trong `MyDrive/models/loccoc-e2-v2v3-clean90-01/`.

### Kết quả lượt ViHSD + v2/v3

Lượt `loccoc-e2-v2v3-clean90-01` đã hoàn tất epoch 3–7 trên Colab Tesla T4 với seed 42 và tổng 8.930 bước. Notebook chấm lại E2 và chấm từng checkpoint mới trên cùng 2.351 câu **ViHSD dev** sau lọc trùng. Mỗi checkpoint có ngưỡng riêng và hiện đúng 1.714/1.904 CLEAN (90,02%). Mẫu OFFENSIVE hoặc HATE đạt điều kiện hiện mặc định được tính là lọt.

| Checkpoint | Macro-F1 dev | OFFENSIVE lọt / 199 | HATE lọt / 248 | Tổng lọt / 447 |
| --- | ---: | ---: | ---: | ---: |
| Epoch 2 ViHSD | 67,50% | 44 | 46 | 90 |
| Epoch 3 v2/v3 | 67,27% | 54 | 54 | 108 |
| Epoch 4 v2/v3 | 69,09% | 51 | 49 | 100 |
| Epoch 5 v2/v3 | 66,01% | 49 | 52 | 101 |
| Epoch 6 v2/v3 | 66,83% | 58 | 54 | 112 |
| Epoch 7 v2/v3 | 65,32% | 61 | 55 | 116 |

Epoch 4 có ít vi phạm lọt nhất trong nhánh v2/v3 và để lọt thêm 7 OFFENSIVE cùng 3 HATE so với epoch 2. Ngưỡng CLEAN khóa trên dev là `0.8036720156669617` cho epoch 2 và `0.9139506220817566` cho epoch 4. Hai checkpoint dùng chung 6.680 câu ViHSD test và cùng mặt nạ `unseen`. Mặt nạ giữ 5.802 câu test có văn bản sau `strip()` khác với ViHSD train, ViHSD dev và CSV bổ sung v2/v3. Do giữ ngưỡng đã khóa, tỷ lệ CLEAN hiện có thể khác nhau giữa hai checkpoint trên test và unseen.

| Tập | Checkpoint | CLEAN hiện | OFFENSIVE lọt | HATE lọt | Tổng lọt | Macro-F1 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Test | Epoch 2 ViHSD | 5.006/5.548 | 125/444 | 148/688 | 273/1.132 | 65,84% |
| Test | Epoch 4 v2/v3 | 5.041/5.548 | 135/444 | 167/688 | 302/1.132 | 65,86% |
| Unseen | Epoch 2 ViHSD | 4.279/4.765 | 116/399 | 137/638 | 253/1.037 | 65,26% |
| Unseen | Epoch 4 v2/v3 | 4.314/4.765 | 122/399 | 154/638 | 276/1.037 | 65,57% |

Đã đối chiếu lại sáu dòng kết quả dev từ 2.351 dòng xác suất và cờ cắt trong `dev_scores.csv`. Bảng test và unseen lấy từ `holdout.csv` theo `locked.json`. Hồ sơ cục bộ tại `D:\PTPM_HDV\models\loccoc-e2-v2v3-clean90-01` có notebook, CSV, `reports.zip` và `DANH_GIA.md`.

### Đánh giá ứng viên trước khi triển khai

- Epoch 2 là mốc nghiên cứu cho mục tiêu hiển thị khoảng 90% CLEAN. Bản demo trước dùng checkpoint `a11680d4` với chính sách `auto-v1`. [Nghiệm thu epoch 7 với auto-v2](comment-moderation-v3.md#nghiệm-thu-epoch-7)
- Cần đo trên tập bình luận LocCoc thật có nhãn độc lập. Dùng ngưỡng đã khóa để đo CLEAN hiện, OFFENSIVE lọt và HATE lọt trên cùng tập. Tỷ lệ 90,02% là kết quả trên dev ViHSD.
- Lượt v2/v3 mới có một seed và hồ sơ không có kết quả nhánh `RUN_CONTROL`. Nhánh đối chứng ViHSD cùng số bước sẽ giúp đo riêng ảnh hưởng của phần dữ liệu bổ sung. Hồ sơ v2 riêng mới có kết quả chạy thử quy trình với mô hình nhỏ.

## LocCoc-HSD v1.0

Dùng các tập ViHSD gốc sau lọc trùng xuyên tập và chia 4.520 câu LocCoc v2/v3 theo nguồn và nhãn với tỷ lệ 80/10/10. Giữ các cặp đối chiếu và nhóm câu gần nhau của LocCoc trong cùng tập. Dữ liệu ViHSD có quyền truy cập riêng, lưu các CSV và gói Colab trong thư mục mô hình cục bộ.

Fine-tune từ `uitnlp/visobert`, seed 42, 10 epoch, batch 16, AdamW 2e-5, Cross-Entropy, 128 token. Chọn ngưỡng riêng trên validation gộp để hiện xấp xỉ 90% CLEAN. So sánh tại cùng số CLEAN hiện, ưu tiên tổng lọt ít nhất, rồi HATE lọt ít nhất, Macro-F1 cao nhất và epoch sớm nhất. Khóa trước khi chấm test. Các mô hình lịch sử đã tiếp xúc với phần dữ liệu này, nên dùng bảng xếp hạng mới cho các lượt cùng giao thức v1.0.

| Tập | ViHSD | V2 | V3 | CLEAN | OFFENSIVE | HATE | Tổng |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Train | 24.046 | 1.216 | 2.400 | 20.221 | 3.445 | 3.996 | 27.662 |
| Validation | 2.257 | 152 | 300 | 1.854 | 427 | 428 | 2.709 |
| Test | 5.542 | 152 | 300 | 4.555 | 624 | 815 | 5.994 |

Đã dựng 36.365 dòng. ViHSD giữ văn bản gốc, bỏ hai câu train rỗng. So khớp NFC, casefold và gộp khoảng trắng để loại 325 dòng validation trùng train và 889 dòng test trùng train/dev. Loại thêm 90 và 249 dòng tương ứng có độ giống RapidFuzz `fuzz.ratio` từ 86/100 với tập trước. ViHSD giữ số lần xuất hiện nội bộ của mỗi tập. Theo cùng khóa chuẩn hóa, số dòng lặp nội bộ lần lượt là 1.535, 19 và 80. Số khóa có nhãn bất đồng là 132, 1 và 6.

LocCoc gồm 3.544 nhóm. Ghép theo 110 cặp đối chiếu, cụm sáu đơn vị liên tiếp hoặc độ giống từ 80/100 sau khi bỏ dấu và chỉ giữ các cụm chữ a–z và chữ số. Đã kiểm tra chéo LocCoc với ViHSD ở 86/100. Train, validation, test có lần lượt 92, 10, 8 cặp. Không phát hiện cặp vượt các ngưỡng này giữa các tập. Câu tương đồng về ngữ nghĩa vẫn có thể tồn tại.

Chạy [script tạo dữ liệu](../../ai-service/scripts/build_loccoc_hsd.py) với thư mục đích riêng bên ngoài Git, Python 3.13, RapidFuzz 3.14.6, NumPy 2.6.0 và bộ nhớ đệm Hugging Face có sẵn ba CSV ViHSD tại revision nêu ở mục 1. [Notebook 10 epoch](../../ai-service/notebooks/visobert_loccoc_hsd_v1_10epochs.ipynb) dùng gói `MyDrive/models/loccoc-hsd-v1.0/loccoc-hsd-v1.0.zip`, kiểm tra manifest và SHA-256 từng tập. Chỉ xếp hạng các epoch hiện đúng 1.669/1.854 CLEAN trên validation. Khi đánh giá test, áp dụng ngưỡng đã khóa và báo riêng theo nguồn. Với 42 CLEAN trong phần LocCoc của mỗi tập validation và test, cần đọc cả số lượng và tỷ lệ.

### Kết quả chạy local ngày 30/12/2026

[Notebook Windows](../../ai-service/notebooks/visobert_loccoc_hsd_v1_local_10epochs.ipynb) chạy `visobert-local-10e-01` trên GTX 1650, PyTorch 2.13.0+cu126, đủ 17.290 bước. Epoch 7 đạt Macro-F1 validation 80,79% và ít vi phạm lọt nhất (58 OFFENSIVE và 58 HATE). Ngưỡng CLEAN khóa trước test là `0.9972832202911377`. OFFENSIVE và HATE dùng ngưỡng 0,90. Tập test gộp đạt accuracy 86,10% và có 305 UNKNOWN, gồm 32 mẫu bị cắt.

| Test | CLEAN hiện | OFFENSIVE lọt | HATE lọt | Tổng vi phạm lọt | Macro-F1 |
| --- | ---: | ---: | ---: | ---: | ---: |
| ViHSD | 4.082/4.513 | 142/394 | 162/635 | 304/1.029 | 64,50% |
| LocCoc tổng hợp | 34/42 | 1/230 | 11/180 | 12/410 | 86,32% |
| Toàn bộ | 4.116/4.555 | 143/624 | 173/815 | 316/1.439 | 73,78% |

Kết quả theo nguồn khác biệt lớn. Cần dữ liệu LocCoc thật có nhãn độc lập để đo hiệu quả thực tế. Đã kiểm tra lại 10 checkpoint và AdamW bằng SHA-256, tính lại quyết định hiển thị, Macro-F1 và các ma trận từ điểm từng câu, đối chiếu bản xuất với epoch 7.
