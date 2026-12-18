# Đánh giá tìm kiếm ảnh thông minh LocCoc

Ngày 14/12/2026.

## Quyết định

Giữ pipeline dịch truy vấn rồi tìm vector và metadata làm cấu hình vận hành. Mô tả, `category`, `subject` và RRF có trọng số đã được triển khai để thử theo cấu hình. Trên hai kho ảnh CIFAR-100, chênh lệch nDCG@10 của nhánh nhãn so với đường cơ sở lần lượt là **+0,030** và **−0,001**. Trên kiểm định Gemini, cấu hình thêm nhãn giảm nDCG@10 từ **0,997** xuống **0,884**. Ngưỡng thử nghiệm trả rỗng cho hai truy vấn có ảnh và chỉ giữ ảnh sai cho truy vấn chân dung. Ưu tiên sửa cách gán nhãn nhóm rộng và xác nhận lại trên một album ảnh thật độc lập trước khi thay đổi mặc định.

## Thiết kế đánh giá

| Bộ dữ liệu | Quy mô và mô hình | Cách đo |
|---|---|---|
| Unsplash | 20 ảnh public của album thử LocCoc. Gemini Flash-Lite sinh nhãn, Gemini Embedding 2 xuất vector 768 chiều gốc cho ảnh và truy vấn. | 10 truy vấn đầu, chia 5 validation và 5 giữ lại. Thêm 10 truy vấn khác để kiểm tra ngưỡng đã chốt, 4 có ảnh và 6 không có ảnh. Dùng Gateway, Post, PostgreSQL, Python và Qdrant tạm. Dùng vector đã thu trước để tách thời gian xử lý tại Gateway khỏi thời gian gọi nhà cung cấp. |
| CIFAR-100 | Hai kho ảnh độc lập, 240 ảnh/kho, 24 chủ thể có ảnh, 8 chủ thể ngoài kho, 6 nhóm. Dùng CLIP ONNX và 384 ảnh tham chiếu không trùng hai kho để dự đoán chủ thể. | 90 truy vấn tiếng Việt thuộc 38 nhóm ý định. Huấn luyện 37 câu, validation 24 câu và test 29 câu. Các biến thể thuộc cùng ý định nằm cùng tập. Hai kho dùng cùng các câu test và cùng cấu hình đã chốt trên kho đầu. |

CIFAR-100 dùng lớp công bố làm đáp án và ảnh tham chiếu để xây mẫu đại diện. Khi xếp hạng, tín hiệu nhãn đến từ dự đoán trên ảnh. Không có caption hay tags người dùng trong CIFAR-100. Cấu hình B ở phép này là vector theo cụm tiếng Anh đối chiếu đã soạn sẵn. Cấu hình B qua Gateway chạy hybrid hiện có, với caption trung tính của bộ thử. Ảnh CIFAR có kích thước 32 × 32 và phép đo ngôn ngữ dùng CLIP tiếng Anh, nên điểm của hai bộ chỉ dùng để so cấu hình bên trong từng bộ. [Nguồn CIFAR-100](https://cave.cs.toronto.edu/kriz/cifar.html) · [CLIP ONNX](https://huggingface.co/Xenova/clip-vit-base-patch32/tree/6b7c523703ae26e39be4b03774966f8571c7f523) · [Điều khoản ảnh Unsplash](https://unsplash.com/license)

Precision@3 tính trên ba vị trí cố định. Recall@10 và độ bao phủ ứng viên top 50 dùng toàn bộ ảnh phù hợp trong kho làm mẫu số. Unsplash dùng nhãn 0/1/2, với gain nDCG là 0/1/3. CIFAR dùng đáp án nhị phân và lấy trung bình theo nhóm ý định. Tỷ lệ trả nhầm ảnh và tỷ lệ bỏ sót được tính riêng trên các truy vấn không có và có đáp án. Nghiệm thu xếp hạng dùng cả nDCG và hai dạng lỗi đầu ra. [ADR đánh giá](../adr/ADR-027-smart-image-search-evaluation.md)

## Kết quả CIFAR-100

Tập test có 9 ý định có ảnh và 3 ý định không có ảnh. C thêm nhãn chủ thể và nhóm. D2 thêm vector câu gốc bên cạnh bản tiếng Anh. D thêm cách diễn đạt đã duyệt. E₀ và E chọn trọng số RRF trên validation. Hồi quy logistic học từ vector, khớp chủ thể/nhóm và khớp nhóm cha yếu.

| Cấu hình | P@3 | Recall@10 | nDCG@10 kho đầu | Bao phủ top 50 | Trả ảnh sai | Trả rỗng sai | nDCG@10 kho lặp |
|---|---:|---:|---:|---:|---:|---:|---:|
| A · Câu gốc | 0,222 | 0,162 | 0,194 | 0,344 | 100% | 0% | 0,162 |
| B · Cụm tiếng Anh | 0,901 | 0,619 | 0,815 | 0,949 | 100% | 0% | 0,837 |
| C · B + nhãn | 0,926 | 0,633 | 0,845 | 0,966 | 100% | 0% | 0,835 |
| E₀ · C + RRF đã chọn | 0,963 | 0,635 | 0,847 | 0,956 | 100% | 0% | 0,832 |
| D2 · C + câu gốc | 0,963 | 0,626 | 0,842 | 0,942 | 100% | 0% | 0,833 |
| D · D2 + diễn đạt đã duyệt | 0,963 | 0,626 | 0,842 | 0,942 | 100% | 0% | 0,833 |
| E · D + RRF đã chọn | 0,963 | 0,641 | 0,850 | 0,945 | 100% | 0% | 0,833 |
| Logistic + ngưỡng validation | 0,790 | 0,311 | 0,509 | 0,966 | 33,3% | 7,4% | 0,562 |

Chênh lệch C − B trên kho đầu là **+0,030**, với khoảng bootstrap ghép cặp 95% **[−0,003, +0,068]** trên 9 ý định có đáp án. Kho lặp đạt **−0,001**. Ngưỡng RRF được chọn là tắt ở cả E₀ và E. Hồi quy logistic giảm trả ảnh sai ở kho đầu, đồng thời làm Recall@10 giảm từ 0,619 xuống 0,311. Trên kho lặp, tỷ lệ trả ảnh sai là 44,4% và trả rỗng sai là 14,8%. Mô hình chủ thể đạt accuracy 72,9%, còn mã nhóm suy ra đạt 95,8% trên kho đầu. [Kết quả theo ý định và từng ảnh](2026-12-14-image-search.json)

## Nhãn Gemini và độ trễ

| Nhãn nhóm | Ảnh đúng | Precision | Recall |
|---|---:|---:|---:|
| `person` | 4 | 57,1% | 100% |
| `vehicle` | 5 | 83,3% | 100% |
| `animal` | 4 | 100% | 100% |
| `food` | 3 | 100% | 100% |
| `plant` | 2 | 100% | 100% |
| `landscape` | 1 | 50,0% | 50,0% |

Ở mức chủ thể nổi bật, `bicycle` có precision 100% và recall 66,7% vì ảnh đua xe được gán `cyclist`. `car`, `dog`, `cat` và `flower` đều đạt 100% precision/recall, với lần lượt 2, 2, 2 và 1 ảnh đúng. Vì số mẫu nhỏ, nên đọc tỷ lệ cùng số ảnh. Với truy vấn `xe`, nDCG@10 giảm từ **0,975** ở B xuống **0,907** khi thêm nhãn. Cụm `phương tiện đường bộ` kéo điểm xuống **0,782** trong đối chứng phát lại.

| Phần đo | Lượt đo | p50 | p95 |
|---|---:|---:|---:|
| Gateway B, lượt lặp | 30 | 30,07 ms | 39,52 ms |
| Gateway C, lượt lặp | 30 | 33,70 ms | 44,49 ms |
| Gateway trọng số nhãn 2, lượt lặp | 30 | 34,07 ms | 39,22 ms |
| Gemini tạo mô tả và nhãn | 20 | 2.617 ms | 3.634 ms |
| Gemini embedding ảnh, 768 gốc | 20 | 1.594 ms | 2.212 ms |
| Gemini embedding truy vấn Việt | 11 | 590 ms | 1.004 ms |
| Gemini dịch và embedding | 11 | 1.498 ms | 2.163 ms |

Mỗi cấu hình Gateway còn có 10 mẫu lượt đầu, báo trong JSON. Các mẫu lặp đo trên localhost với vector truy vấn lưu sẵn. Không cộng trực tiếp hai số p95 để ước lượng độ trễ thật cho người dùng. Phần thu Gemini tối đa 93 lượt theo hình dạng phép thử, gồm 20 mô tả, 20 embedding ảnh, tối đa 33 lượt dịch/embedding ban đầu và tối đa 20 lượt cho kiểm định. Số tiền chưa đo được từ dữ liệu thử. [Chỉ số Gemini](2026-12-14-image-gemini.json) · [Yêu cầu Gateway và hạng nguồn](2026-12-14-image-gateway.json)

## Kiểm định ngưỡng qua Gateway

Validation trên album 20 ảnh chọn RRF với trọng số nhãn **1** và ngưỡng **0,016393442622950824**, sát phía trên điểm đứng đầu của nhánh vector đơn. Trên 5 ý định giữ lại ban đầu, cả B và cấu hình có ngưỡng đạt nDCG@10 **1,000** trên ba truy vấn có đáp án. Ngưỡng giảm trả ảnh sai từ **2/2** xuống **0/2**. Sau khi cố định ngưỡng, chạy thêm 10 ý định trên cùng album để thử khả năng khái quát sang truy vấn khác.

| Cấu hình | P@3 | Recall@10 | nDCG@10 | Trả ảnh khi vô đáp án | Trả rỗng khi có đáp án |
|---|---:|---:|---:|---:|---:|
| B · Hybrid | 0,750 | 1,000 | 0,997 | 6/6 | 0/4 |
| C · B + nhãn, trọng số 1 | 0,500 | 1,000 | 0,884 | 6/6 | 0/4 |
| C + ngưỡng đã khóa | 0,167 | 0,250 | 0,250 | 0/6 | 2/4 |

Ngưỡng giữ được ảnh `ô tô`, bỏ hết ảnh của `đồ ăn` và `phong cảnh`, còn truy vấn `chân dung` chỉ giữ ảnh sai. Mỗi cấu hình chạy 40 lượt, tất cả trả HTTP 200. Chấm chất lượng theo 10 truy vấn riêng biệt, không dùng 40 lượt lặp như 40 đánh giá độc lập. Hai lượt thu vector cho `bàn phím` và `đàn violin` dùng fallback tiếng Việt khi dịch hết thời gian. Cả ba cấu hình phát lại đúng cùng vector cho những câu này. [Dữ liệu kiểm định qua Gateway](2026-12-14-image-challenge.json)

## Kiểm thử triển khai

- Python đạt **112/112** ca. Hợp đồng thử với Redis và Qdrant thật bao phủ xác thực nội bộ, kiểm tra phạm vi owner và giới hạn gọi Gemini.
- Maven build thành công trong thư mục riêng. **87 ca đạt, 2 ca tích hợp có điều kiện**. Bộ tích hợp Moments trên Docker chạy thành công, gồm Java gọi endpoint Python, PostgreSQL, Qdrant, Redis và S3 tương thích. Backfill đã qua kiểm tra xem trước, phạm vi tài khoản và chạy lặp. Báo cáo Gateway có **240/240** lượt HTTP 200 trên hai vòng thử.
- Flutter đạt **10/10** ca liên quan, gồm ca tìm kiếm trả danh sách rỗng. Bộ kiểm tra công thức đánh giá đạt **4/4**.

## Tái lập

Bộ thử có tập đáp án, kết quả từng truy vấn, trọng số và ngưỡng đã chọn, số mẫu, lỗi dịch và mã chạy lại. Tác vụ mô tả khi lập chỉ mục, lọc kết quả theo cấu hình và truy hồi nhãn đều có đường kiểm thử riêng. [Hướng dẫn chạy](../../evaluation/image_search/README.md)
