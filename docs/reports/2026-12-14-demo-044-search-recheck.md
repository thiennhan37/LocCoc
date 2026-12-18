# Kiểm tra lại API tìm ảnh của tài khoản demo 044

Ngày 14/12/2026. Các yêu cầu dùng token nhận qua đăng nhập thực và gọi `GET /moments`, `POST /moments/search` qua Gateway. Tài khoản `snap_demo_044@example.test` có hai ảnh thử đã lập chỉ mục, gồm xe đạp và salad, cùng một ảnh có `indexStatus=failed` và chưa có điểm Qdrant. Caption và tags của cả ba ảnh đều trống. Hai ảnh đã lập chỉ mục vẫn có đúng một điểm Qdrant mỗi ảnh.

## Tái hiện trên API đang phục vụ app

| Truy vấn | Chế độ thường | Bắt buộc tìm theo nội dung |
|---|---|---|
| `food` | HTTP 200, `metadata_only`, 0 ảnh | HTTP 503 |
| `đồ ăn` | HTTP 200, `metadata_only`, 0 ảnh | HTTP 503 |
| `bike` | HTTP 200, `metadata_only`, 0 ảnh | HTTP 503 |

Cả ba phản hồi thường báo `semanticStatus=unavailable`, `reason=PROVIDER_QUOTA_EXHAUSTED`. Redis ghi 100/100 lượt trong ngày UTC. Tìm theo văn bản khi dự phòng chỉ có caption, tags và địa điểm để đối chiếu, nên không tìm được các đối tượng trong ảnh ở đây. HTTP 200 ở chế độ dự phòng vẫn có thể trả danh sách rỗng khi dịch vụ tìm theo nội dung không khả dụng.

Mức 100 là giới hạn ngày của LocCoc. Dịch Flash-Lite, embedding ảnh và embedding truy vấn cùng trừ vào bộ đếm này. LocCoc giữ lượt trước khi gọi Google, kể cả lần gọi hết thời gian. Trong ảnh AI Studio, 7/100 ở cột RPM là đỉnh lượt/phút của riêng Embedding 2 trong khoảng 28 ngày đang xem. Cột RPD riêng của Embedding 2 hiển thị 65/1.000. Cấu hình thường có giá trị tăng tạm lên 150 với thời hạn 18/11/2026, nên khi đo giới hạn có hiệu lực là 100. Khóa cấu hình embedding khớp tiền tố và tám ký tự cuối của khóa người dùng dùng để đối chiếu. [Tài liệu giới hạn Gemini](https://aistudio.google.com/docs/rate-limits)

## Thử lại qua API với Gemini thật

Sau khi được duyệt tối đa sáu lượt bổ sung, chạy Gateway, Post và AI riêng trên loopback. Dùng cùng tài khoản, PostgreSQL, Qdrant, mô hình 768 chiều và khóa hiện tại. Gọi ba truy vấn với `requireSemantic=true`, cách nhau 32 giây để tôn trọng giới hạn theo phút. Bộ đếm Redis tăng từ 100 lên 105. Phiên riêng đã dừng và app vẫn dùng cấu hình ngày 100.

| Truy vấn | HTTP / chế độ | Xếp hạng | Cosine hạng 1 / hạng 2 | Độ trễ |
|---|---|---|---|---:|
| `food` | 200 / hybrid | Salad, xe đạp | 0,6536 / 0,5307 | 2.010 ms |
| `đồ ăn` | 200 / hybrid | Salad, xe đạp | 0,6536 / 0,5307 | 1.988 ms |
| `bike` | 200 / hybrid | Xe đạp, salad | 0,6190 / 0,5540 | 2.667 ms |

Trong hai ảnh đã lập chỉ mục và có nhãn đối chứng, Precision@1 đạt 3/3 và Recall@2 đạt 3/3. Precision@2 là 0,5 vì mỗi truy vấn vẫn trả một ảnh sai ở hạng hai. Ảnh thứ ba chưa có vector, nên độ bao phủ lập chỉ mục của tài khoản là 2/3. Các số này chỉ xác nhận ba truy vấn trên album nhỏ.

Giữ Embedding 2 cho tìm kiếm ảnh. Embedding 1 nhận văn bản và dùng không gian vector khác, nên đổi riêng mô hình tạo vector truy vấn sẽ làm mất tính tương thích với vector ảnh đang có. Vấn đề hiện tại là ngân sách nội bộ dùng chung. Tách dung lượng dành cho lập chỉ mục và tìm kiếm hoặc hiệu chỉnh giới hạn ngày theo ngân sách đã duyệt sẽ giải quyết nguyên nhân trực tiếp. [Tài liệu Embedding của Google](https://aistudio.google.com/docs/embeddings)

## Phạm vi kiểm thử lần trước

Lượt Pixel 9 chỉ xác nhận một ảnh mèo có thể tải, lập chỉ mục và tìm lại. Lượt qua Gateway với `xe đạp` lặp năm lần cùng một câu trên hai ảnh. Đó là kiểm thử khói, chưa bao phủ ba câu người dùng báo lỗi, các câu không có đáp án hoặc hành vi khi hết quota. Hai phép đo ảnh CIFAR thuộc bộ đối chứng offline với CLIP. [Báo cáo kiểm thử Pixel 9](2026-12-14-pixel9-gemini-live.md)

Dữ liệu từng yêu cầu và dấu vết điểm nằm trong thư mục cục bộ `logs/pixel-search`, ở các tệp `demo-044-queries.json`, `demo-044-queries-live.json` và `demo-044-post.log`. [Script gọi API](../../evaluation/image_search/check-live-queries.mjs)

## Hạn mức tạm cho lượt kiểm thử trên Gateway chính

AI service cục bộ phục vụ app được khởi động lại với giới hạn ngày **500 lượt** đến **07:00 ngày 15/12/2026, giờ Việt Nam**. Mức này được truyền trong môi trường của tiến trình, và quay về mức 100 khi hết hạn hoặc khi khởi động lại theo cấu hình thông thường. Tại lúc áp dụng, bộ đếm Redis đang ở 105. Hạn mức theo phút là 5 cho nhóm dịch và embedding truy vấn, và 5 cho embedding ảnh. Mức 500 là tổng lượt gọi mà LocCoc cho phép trong ngày, gồm cả Flash-Lite và Embedding 2.

Trên Gateway chính, gọi lại ba truy vấn với `requireSemantic=true`. Cả ba trả HTTP 200 và `hybrid`, với salad đứng đầu cho `food` (2.428 ms) và `đồ ăn` (2.297 ms), xe đạp đứng đầu cho `bike` (2.203 ms). Bộ đếm tăng từ 105 lên 110. Lúc kết thúc phép đo, còn 390 lượt trong giới hạn ngày cục bộ. Dữ liệu API lần này nằm ở `logs/pixel-search/demo-044-queries-quota-test.json`.

LocCoc dùng Gemini 3.1 Flash-Lite để dịch câu truy vấn văn bản và nhận JSON theo schema. Hai model Live Translate trong AI Studio phục vụ dịch lời nói theo thời gian thực. [Gemini 3.1 Flash-Lite](https://aistudio.google.com/docs/models/gemini-3.1-flash-lite) · [Gemini 4 Live Translate](https://aistudio.google.com/docs/models/gemini-4-live-translate) · [Gemini 3.5 Live Translate](https://aistudio.google.com/docs/models/gemini-3.5-live-translate-preview)
