# Kiểm thử LocCoc qua Pixel 9 và Gemini thật

Ngày 14/12/2026, múi giờ Việt Nam. Dùng Gemini Embedding 2 ở profile `gemini2-d768-imgv1-queryv1`. Gateway chuyển yêu cầu sang Post service cục bộ với database thử `pixel_image_search_eval`. Lượt Pixel 9 dùng phiên `ngoclinh_hn` đang mở trên app, theo chủ sở hữu trong dữ liệu Post và Qdrant. Lượt kiểm tra riêng qua Gateway dùng `snap_demo_044`. Cấu hình tìm kiếm là hybrid hiện tại.

## Kết quả

| Đường chạy | Kiểm tra | Kết quả |
|---|---|---|
| Pixel 9 MediaStore | Chép lô Unsplash vào thư viện Android | 20/20 ảnh được MediaStore nhận trong thư mục `Pictures/LocCocSearchPilot`. |
| Pixel 9 → LocCoc → Gateway → Gemini → Qdrant | Mở Khoảnh khắc, chọn ảnh mèo từ thư viện, lưu với chú thích trống | Ảnh chuyển sang `ready`. Giới hạn trên cho thời gian từ lúc bấm lưu đến lúc phép dò thấy `ready` là **4,599 giây**. Qdrant có đúng một điểm, khớp ID ảnh và chủ sở hữu, phiên bản 1, 768 chiều, norm gần 1. |
| Pixel 9 → tìm ảnh trong LocCoc | Gõ `meo` rồi bấm tìm | App hiển thị ảnh mèo vừa tải. Bộ đếm Gemini tăng từ 98 lên 100 trong lượt tìm. Thư viện của tài khoản trên app có một ảnh lúc đo. |
| Gateway → Post → Gemini → Qdrant | Tải ảnh xe đạp và ảnh đĩa salad vào cùng album thử, với caption trống | Cả hai ảnh có HTTP 200 và đúng một điểm 768 chiều trong Qdrant. Thời gian từ lúc gửi yêu cầu tải đến khi thấy `ready` lần lượt **4,021 giây** và **4,082 giây**. |
| Gateway → tìm ảnh | Gọi `xe đạp` năm lần, cùng album, bật `requireSemantic` | Cả 5 lượt trả HTTP 200 ở chế độ `hybrid`. Ảnh xe đạp luôn đứng đầu và salad đứng thứ hai. Với một ảnh đúng, Precision@1 = 1, Recall@10 = 1, Precision@2 = 0,5. |

Lượt Gateway đầu mất **4.533 ms** và log AI ghi bản dịch hết thời gian, sau đó embedding câu gốc thành công. Bốn lượt sau mất **421–573 ms**. Các lượt lặp chỉ kiểm tra khả năng trả cùng thứ hạng và quan sát thời gian xử lý có bộ nhớ đệm.

## Phạm vi kết luận

Phép thử xác nhận đường chọn ảnh trên Android, tải vào LocCoc, lập chỉ mục thật và tìm lại ảnh hoạt động. Kết quả salad đứng thứ hai cho thấy hybrid vẫn có thể trả thêm ảnh không liên quan ngay cả khi tìm đúng ảnh ở hạng đầu. Ba ảnh đã lập chỉ mục và hai ý định tìm kiếm riêng biệt chỉ đủ cho kiểm tra khói. Cần một album thật có nhãn độc lập và nhiều truy vấn không có đáp án để đo chất lượng ổn định.

Quota Gemini trong Redis tăng từ **93/100 lên 100/100** trong cửa sổ thử. Phần còn lại của lô gồm các ảnh đã có trên Pixel 9 và chưa gửi vào Post service. Giới hạn được tính theo ngày UTC. Lô mở rộng còn cần quota cho mỗi embedding ảnh, dịch và embedding truy vấn, cùng lượt mô tả ảnh nếu thử nhánh nhãn. [Báo cáo đánh giá trước trên hai kho CIFAR và album Gemini](2026-12-14-smart-image-search.md)

## Dữ liệu kiểm chứng

Script [live-pilot.mjs](../../evaluation/image_search/live-pilot.mjs) thực hiện lượt Gateway bằng tài khoản thử qua API thật. Các tệp `logs/pixel-search/live-pilot.json`, `logs/pixel-search/device-vector.json` và `logs/pixel-search/pixel9-meo-result.png` giữ thứ hạng, số đo, đối chiếu vector và ảnh màn hình sau truy vấn. Máy ảo đang mở màn hình kết quả để kiểm tra lại.
