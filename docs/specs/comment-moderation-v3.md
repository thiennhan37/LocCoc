# Kiểm duyệt bình luận v3 · ViSoBERT và ViHSD

**Luồng demo dùng kiểm duyệt tự động `auto-v1` với ViSoBERT.** Post tự xác định phạm vi hiển thị khi dự đoán đạt ngưỡng. Bình luận chưa đủ cơ sở giữ trạng thái `UNKNOWN` và chỉ tác giả thấy nếu còn truy cập được chuỗi.

## Thứ tự triển khai

### 1. Có mô hình chạy được tại máy demo

- [x] Xác nhận quyền truy cập [ViHSD](https://huggingface.co/datasets/uitnlp/vihsd), phiên bản dữ liệu, các tập train, validation, test và ánh xạ `0 CLEAN`, `1 OFFENSIVE`, `2 HATE`. Dùng cho demo học tập và ghi nguồn.
- [x] Kiểm tra checkpoint hiện có. Nếu cần huấn luyện, dùng [uitnlp/visobert](https://huggingface.co/uitnlp/visobert) với đầu phân loại ba lớp, Cross-Entropy, AdamW, learning rate 2e-5, độ dài ban đầu 128 token, batch theo VRAM. Chọn checkpoint theo Macro-F1 trên validation. Đầu phân loại mới khởi tạo cần được huấn luyện trước khi dùng.
- [x] Lưu model, tokenizer, mapping nhãn, cấu hình tiền xử lý và phiên bản cùng nhau. Khởi động lại FastAPI từ bản lưu cục bộ, chạy thử một câu và kiểm tra ba xác suất hữu hạn trong [0, 1], tổng xấp xỉ 1. Chỉ báo sẵn sàng sau khi nạp thành công.

Bản đánh giá dùng `train.csv`, `dev.csv` và `test.csv` tại revision `88e81b36ca376867640dad9df295e0f7d499ab80`. [Kho dữ liệu ViHSD](https://huggingface.co/datasets/uitnlp/vihsd/tree/88e81b36ca376867640dad9df295e0f7d499ab80)

Checkpoint được chọn có kiến trúc `XLMRobertaForSequenceClassification`, trọng số SafeTensors và tokenizer đi kèm. Model card ghi base `uitnlp/visobert`, dữ liệu `uitnlp/vihsd` và Macro-F1 test 0,6833 do tác giả công bố. Config xác nhận ba nhãn theo đúng thứ tự. [Checkpoint đã ghim](https://huggingface.co/duydotpy/visobert-vihsd-moderation/tree/a11680d4d8d3b423cdcd859c0ff7daeebec8620e)

Smoke test FastAPI qua hai lần nạp checkpoint trả cùng ba xác suất, tổng xấp xỉ 1. “Ảnh đẹp quá” → CLEAN 0,9920; “Ảnh hơi tối, mình chưa thích lắm” → CLEAN 0,9746; “Mày đúng là đồ vô dụng” → CLEAN 0,8232 (bỏ sót công kích). Đầu vào dài trả `truncated=true`. [Chạy lại smoke test](../../ai-service/README.md)

#### Đánh giá checkpoint trên ViHSD

Đọc thành công cả ba tập từ revision đã ghi ở trên. Số mẫu theo thứ tự CLEAN / OFFENSIVE / HATE: train 19.886 / 1.606 / 2.556 (hai văn bản trống), dev 2.190 / 212 / 270, test 5.548 / 444 / 688. Chạy trên CPU, lấy nhãn có xác suất lớn nhất và dùng cùng giới hạn 128 token như API. Dev có 8 mẫu bị cắt, test có 35. Các mẫu này vẫn được tính trong báo cáo phân loại.

| Tập | Accuracy | Macro-F1 | F1 CLEAN | F1 OFFENSIVE | F1 HATE |
| --- | ---: | ---: | ---: | ---: | ---: |
| dev | 86,12% | 64,16% | 93,04% | 45,16% | 54,27% |
| test | 85,40% | 59,94% | 92,61% | 40,69% | 46,53% |

Ma trận nhầm lẫn (hàng là nhãn thật, cột là nhãn dự đoán, thứ tự CLEAN / OFFENSIVE / HATE):

- Dev `[[2086, 66, 38], [96, 91, 25], [112, 34, 124]]`.
- Test `[[5270, 161, 117], [221, 177, 46], [342, 88, 258]]`.

Trên test, 563/1.132 mẫu OFFENSIVE hoặc HATE bị dự đoán CLEAN. Macro-F1 đo được thấp hơn 8,39 điểm phần trăm so với model card, với cấu hình suy luận ghi ở trên. Chưa xác định nguyên nhân chênh lệch. [Script đánh giá](../../ai-service/scripts/evaluate_moderation.py)

#### Phân tích lỗi trên dev

Đọc lại toàn bộ 212 mẫu OFFENSIVE và 270 mẫu HATE bằng checkpoint cùng cấu hình 128 token. Bảng chỉ đếm các mẫu có nhãn dự đoán CLEAN.

| Nhãn thật | P(CLEAN) < 0,50 | 0,50 đến < 0,80 | 0,80 đến < 0,95 | ≥ 0,95 | Có cắt token |
| --- | ---: | ---: | ---: | ---: | ---: |
| OFFENSIVE | 3 | 20 | 25 | 48 | 0 |
| HATE | 0 | 23 | 28 | 61 | 1 |

Ví dụ OFFENSIVE có câu chứa “dell ra gì” (CLEAN 0,646) và câu pha tiếng Anh để mỉa mai (0,984). Trong HATE, một mẫu viết tiếng Việt không dấu được chấm CLEAN 0,979; một câu nói về Bắc Hàn (0,890) khó xác định đối tượng bị nhắm tới khi đọc riêng lẻ. Các ví dụ gợi ý kiểm tra biến thể chính tả, công kích gián tiếp và ngữ cảnh hội thoại. Chưa có phân loại nguyên nhân cho toàn bộ tập lỗi. Chỉ một trong 208 lỗi liên quan đến đầu vào bị cắt; 109 lỗi có P(CLEAN) ≥ 0,95. Cần đo cả số bình luận sạch bị giữ ở mỗi ngưỡng trước khi chọn chính sách tự động.

#### Quét ngưỡng trên ViHSD dev

Dùng checkpoint và tokenizer 128 token của Phase 1. Vào chế độ mặc định khi nhãn dự đoán là CLEAN, điểm đạt ngưỡng và văn bản không bị cắt. Mẫu sạch dưới ngưỡng, bị cắt hoặc dự đoán thành lớp khác đều tính là bị giữ khỏi chế độ mặc định.

| Ngưỡng CLEAN | OFFENSIVE lọt | HATE lọt | Tổng vi phạm lọt / 482 | CLEAN bị giữ / 2.190 |
| ---: | ---: | ---: | ---: | ---: |
| 0,50 | 93 | 111 | 204 | 117 |
| 0,70 | 78 | 102 | 180 | 167 |
| 0,80 | 73 | 88 | 161 | 203 |
| 0,90 | 60 | 74 | 134 | 287 |
| 0,95 | 48 | 60 | 108 | 396 |
| 0,975 | 39 | 50 | 89 | 539 |
| 0,99 | 24 | 33 | 57 | 782 |
| 0,995 | 18 | 20 | 38 | 1.051 |
| 0,999 | 0 | 1 | 1 | 1.853 |

Cấu hình thử `auto-v1` chọn 0,99 cho CLEAN và 0,90 cho OFFENSIVE/HATE. Trong 782 mẫu sạch bị giữ khỏi mặc định, 760 là UNKNOWN, 13 nhận OFFENSIVE và 9 nhận HATE. Chế độ mở rộng hiện thêm 7 mẫu HATE thực bị dự đoán OFFENSIVE. Tổng cộng 1.045 mẫu thuộc UNKNOWN. So với 0,995, ngưỡng CLEAN 0,99 hiện mặc định thêm 269 mẫu sạch và để lọt thêm 19 mẫu vi phạm. Xem kết quả test sau khi khóa cấu hình ở phần Phase 3. [Script đánh giá](../../ai-service/scripts/evaluate_moderation.py)

#### Phase 3 · Ngưỡng chốt trước khi đánh giá test

Giữ `auto-v1` ở 0,99 cho CLEAN và 0,90 cho OFFENSIVE/HATE. Với mục tiêu giữ ít nhất 60% mẫu CLEAN thật trong chế độ mặc định của demo, 0,99 có ít mẫu vi phạm lọt nhất trong các ngưỡng đã thử đạt mục tiêu (1.408/2.190 CLEAN được hiện). 0,995 chỉ hiện 1.139/2.190 CLEAN. Với hai nhãn hạn chế, 0,90 giữ hơn 70% số mẫu dự đoán đúng của mỗi nhãn tại mốc 0,80 (49/64 OFFENSIVE, 71/89 HATE), đồng thời giảm số CLEAN nhận mức hạn chế từ 45 xuống 22. 0,95 không đáp ứng mức giữ này. Các mục tiêu trên là tiêu chí cho bản demo. Cấu hình được khóa trước khi đánh giá test.

#### Kết quả Phase 3 trên ViHSD test

Chạy đúng cấu hình đã chốt trên đủ 6.680 mẫu test. Hàng là nhãn ViHSD, cột là mức do chính sách áp dụng:

| Nhãn thật | CLEAN | OFFENSIVE | HATE | UNKNOWN |
| --- | ---: | ---: | ---: | ---: |
| CLEAN | 3.567 | 36 | 43 | 1.902 |
| OFFENSIVE | 57 | 79 | 17 | 291 |
| HATE | 79 | 16 | 119 | 474 |

- Mặc định có 136/1.132 mẫu vi phạm lọt (12,01%), gồm 57 OFFENSIVE và 79 HATE.
- Mặc định giữ 1.981/5.548 mẫu CLEAN (35,71%), gồm 1.902 UNKNOWN và 79 mẫu nhận mức hạn chế.
- UNKNOWN có 2.667/6.680 mẫu (39,93%), trong đó 2.632 vì điểm thấp và 35 vì bị cắt ở 128 token.
- Chế độ mở rộng của bạn bè hiện thêm 16 mẫu HATE nhận mức OFFENSIVE, nâng tổng số mẫu HATE người xem có thể đọc lên 95/688.

Chạy lại từ `ai-service` bằng `python -m scripts.evaluate_moderation_policy test --clean 0.99 --restricted 0.90`. [Script đo chính sách](../../ai-service/scripts/evaluate_moderation_policy.py)

### 2. Kiểm duyệt tự động từ đầu đến cuối

1. Flutter gửi yêu cầu tạo hoặc sửa qua [API bình luận](post-comments.md). Post kiểm tra quyền, dùng lại bản ghi khi yêu cầu tạo có cùng `requestId` và lưu phiên bản nội dung mới ở `UNKNOWN` với lý do `AI_PENDING`.
2. Sau khi lưu, Post gọi nội bộ `POST /api/v1/moderation/predict`. AI trả nhãn dự đoán, ba xác suất, `model_version` và cờ `truncated`.
3. Post chỉ áp dụng kết quả cho đúng phiên bản còn hiệu lực. Với đầu vào nguyên vẹn, `CLEAN` cần điểm ít nhất 0,99, còn `OFFENSIVE` và `HATE` cần ít nhất 0,90. Kết quả đạt ngưỡng nhận trạng thái `APPROVED` và mức hiển thị tương ứng.
4. Điểm thấp, đầu vào bị cắt hoặc AI lỗi hay quá hạn giữ bình luận ở `UNKNOWN` với lý do tương ứng là `LOW_CONFIDENCE`, `TRUNCATED` hoặc `AI_UNAVAILABLE`. Nếu Post dừng trước khi ghi kết quả, bản ghi giữ `AI_PENDING`. Flutter hiện “Bình luận chưa được hiển thị” cho tác giả.

Áp dụng các migration theo thứ tự trong [hợp đồng API bình luận](post-comments.md). [Migration 007](../../post-service/migrations/007-auto-comment-moderation.sql) chuyển các bản còn chờ từ luồng cũ sang `UNKNOWN` với lý do `LEGACY_PENDING`. Cấu hình `MODERATION_MODEL_DIR` trên AI theo [hướng dẫn chạy mô hình](../../ai-service/README.md) và `POST_AI_SERVICE_URL` cùng thông tin xác thực nội bộ trên Post. [ADR-031](../adr/ADR-031-comment-moderation.md)

### 3. Phạm vi hiển thị

Post áp dụng mức hiển thị do `auto-v1` xác định cho từng phiên bản. Bảng dưới đây mô tả những gì người xem khác tác giả thấy khi có quyền xem bài.

| Mức hiển thị | Mặc định | **Xem bình luận có thể gây khó chịu** | Chủ bài chọn **Xem tất cả** |
| --- | --- | --- | --- |
| `CLEAN` | Hiện | Hiện | Hiện |
| `OFFENSIVE` | Ẩn | Hiện | Hiện |
| `HATE` | Ẩn | Ẩn | Hiện |
| `UNKNOWN` | Ẩn | Ẩn | Ẩn |

- [x] Post kiểm tra quyền xem bài và vai trò chủ bài, lọc trước phân trang, đếm trả lời và mở luồng con. Các chế độ vẫn tôn trọng thao tác ẩn và xóa.
- Tác giả có thể xem bình luận `UNKNOWN` của mình nếu còn truy cập được chuỗi. Với `HATE`, chủ bài mở từng bình luận để đọc.
- [ ] Kiểm tra tạo, trả lời, sửa, gửi lại cùng `requestId`, kết quả AI của bản cũ đến muộn, ẩn và xóa. Nội dung bình luận có giới hạn 1.000 ký tự Unicode và mô hình có giới hạn 128 token. Đầu vào bị cắt khi suy luận giữ `UNKNOWN`.

### Kiểm thử trên database demo · 29/12/2026

Database `posts` của Compose LocCoc có 218 bài tại thời điểm sao lưu schema và áp dụng migration 004–007. Post khởi động với Hibernate validate. Kiểm thử dùng phiên Auth thật và đi qua Gateway, User Service, Post, PostgreSQL và FastAPI chạy ViSoBERT. Mỗi mức hiển thị được tạo bằng dự đoán thật. Ví dụ có điểm `CLEAN` 0,9746 giữ `UNKNOWN`. Các lượt đọc xác nhận quyền `ALL` của chủ bài, ẩn `UNKNOWN` với người đọc và loại trả lời `UNKNOWN` khỏi số đếm của chủ bài. Đợt này cũng kiểm tra gửi trùng và phân loại lại khi sửa.

### Nghiệm thu Phase 3 trên Android · 29/12/2026

Bài kiểm thử tích hợp chạy trên Pixel 9 giả lập (Android 17), dùng màn bình luận Flutter, Auth, Gateway, Post, PostgreSQL demo và FastAPI thật. Bạn bè thấy đúng DEFAULT/EXPANDED và API từ chối ALL. Chủ bài xem HATE trong ALL sau khi mở từng bình luận. UNKNOWN hiện riêng với tác giả. Trong lúc tạm dừng tiến trình FastAPI, tác giả gửi bình luận qua giao diện Android và PostgreSQL lưu UNKNOWN với lý do AI_UNAVAILABLE. Bạn bè và chủ bài đều không thấy. Sau khi FastAPI hoạt động lại, tác giả sửa nội dung và bản đủ ngưỡng CLEAN hiện với bạn bè. Đã dọn tài khoản, bài viết và cấu hình Android tạm. Số bài có sẵn trong database demo vẫn là 218.

### 4. Nghiệm thu trên máy trình bày

Chuẩn bị một bài viết bạn bè và các tài khoản chủ bài, người viết bình luận và bạn bè. Ghi dự đoán thực tế khi chạy thử câu mẫu. Kiểm tra cả ba phạm vi tự động và một bình luận UNKNOWN.

| Kịch bản | Điều cần quan sát |
| --- | --- |
| “Ảnh đẹp quá” và “Ảnh hơi tối, mình chưa thích lắm” | “Ảnh đẹp quá” đạt ngưỡng CLEAN. Lời chê bình thường mẫu hiện tại nằm dưới 0,99 và thành UNKNOWN |
| Kết quả `OFFENSIVE` đạt ngưỡng | Ẩn mặc định. Bạn bè thấy sau khi bật **Xem bình luận có thể gây khó chịu**. Chủ bài thấy khi chọn **Xem tất cả** |
| Kết quả `HATE` đạt ngưỡng | Chỉ chủ bài thấy sau khi chọn **Xem tất cả** và mở nội dung từng bình luận. Bạn bè vẫn không thấy khi bật **Xem bình luận có thể gây khó chịu** hoặc gửi yêu cầu **Xem tất cả** trực tiếp tới API |
| `UNKNOWN` | Tác giả thấy “Bình luận chưa được hiển thị”. Bạn bè và chủ bài đều chưa thấy nội dung trong luồng bình luận, kể cả khi bật chế độ xem mở rộng |
| Bình luận bị chủ bài ẩn thủ công hoặc bình luận gốc nằm ngoài phạm vi hiển thị | Chế độ xem mở rộng vẫn tôn trọng trạng thái ẩn thủ công và phạm vi hiển thị của chuỗi |
| Sửa một bình luận đang hiển thị thành nội dung công kích | Bản sửa bắt đầu ở `UNKNOWN` và được phân loại lại. Kết quả chỉ áp dụng cho phiên bản tương ứng |
| Dừng AI rồi gửi bình luận | Flutter nhận UNKNOWN trong thời hạn cấu hình và nội dung nằm ngoài các chế độ xem của người đọc |
| Khởi động lại AI và gửi câu mới | Nạp đúng checkpoint cục bộ, xử lý bình thường và không tạo bản ghi trùng khi gửi lại |

- [x] Chạy trọn kịch bản hai lần liên tiếp, gồm một lần sau khi khởi động lại. Ghi phiên bản model, ngưỡng, thời gian phản hồi, lỗi còn gặp và cách khởi động lại. Lưu video dự phòng sau khi chạy thành công.
- [x] Đo lại Macro-F1, F1 mỗi nhãn và ma trận nhầm lẫn trên test sau khi chốt cấu hình. Ghi riêng các ca LocCoc bên dưới. Điểm 0,66 là mốc tham khảo nghiên cứu. Tiêu chí demo là hành vi quan sát được ở bảng trên.

#### Kết quả nghiệm thu trên máy demo · 29/12/2026

**Đạt hai lượt liên tiếp** trên Windows với Pixel 9 giả lập chạy Android 17, dùng màn bình luận Flutter, Auth, Gateway, User, Post, PostgreSQL demo và FastAPI ViSoBERT. Trước lượt hai, khởi động lại Gateway, Auth, User, Post và FastAPI, xác nhận từng cổng do tiến trình mới lắng nghe. Mỗi lượt dùng một bài `FRIENDS` và ba tài khoản tạm đại diện cho chủ bài, tác giả và bạn bè.

- Bạn bè thấy `CLEAN` mặc định và thêm `OFFENSIVE` ở chế độ mở rộng. Gọi `ALL` bằng tài khoản bạn bè trả HTTP 403. Chủ bài thấy `HATE` trong `ALL` sau khi mở từng bình luận. `UNKNOWN` hiện trạng thái riêng cho tác giả.
- Sửa `CLEAN` thành `OFFENSIVE` ghi phiên bản 2 và đổi phạm vi hiển thị. Chủ bài ẩn bình luận gốc có trả lời đã duyệt. Chủ bài trong `ALL` và bạn bè trong `EXPANDED` đều không truy cập được chuỗi đó, API trả HTTP 404.
- Khi FastAPI dừng, gửi từ màn bình luận Android lưu `UNKNOWN / AI_UNAVAILABLE` trong PostgreSQL. Sau khi FastAPI nạp lại cùng checkpoint, bình luận mới nhận `CLEAN`. Gửi lại cùng `requestId` trả cùng ID và PostgreSQL chỉ có một bản ghi tương ứng.

| Thao tác đo từ Android | Lượt 1 | Lượt 2 sau khi khởi động lại |
| --- | ---: | ---: |
| Gửi `CLEAN` đầu tiên | 2.151 ms | 1.216 ms |
| Gửi `OFFENSIVE` | 120 ms | 125 ms |
| Gửi `HATE` | 101 ms | 108 ms |
| Gửi câu nhận `UNKNOWN / LOW_CONFIDENCE` | 107 ms | 124 ms |
| Sửa `CLEAN` thành `OFFENSIVE` | 94 ms | 116 ms |
| Từ lúc bấm gửi khi AI tắt đến khi giao diện hiện `UNKNOWN` | 658 ms | 756 ms |
| Khởi động lại FastAPI đến khi `/health` trả 200 | 19,33 giây | 17,23 giây |
| Gửi `CLEAN` sau khi AI hoạt động lại | 175 ms | 171 ms |
| Gửi lại cùng `requestId` | 45 ms | 54 ms |

Hai lượt dùng `duydotpy/visobert-vihsd-moderation@a11680d4d8d3b423cdcd859c0ff7daeebec8620e`, chính sách `auto-v1` và ngưỡng 0,99 / 0,90 / 0,90. Một lượt chuẩn bị bị lệch cấu hình vì tiến trình Post cũ còn giữ cổng. Đã sửa cách khởi chạy Java và xác minh PID lắng nghe trước khi bắt đầu hai lượt nghiệm thu. Kiểm thử backend bình luận đạt 13/13. Đã dọn bài, bình luận và tài khoản tạm, xác nhận số bài demo trở về 218.

Video Android dài 36 giây, ghi ở lượt hai. Các tệp được lưu trên máy demo. [Video dự phòng](../../.codex-output/phase4-moderation/demo-label-binh-luan.mp4) · [Log lượt 1](../../.codex-output/phase4-moderation/android-run-1.log) · [Log lượt 2](../../.codex-output/phase4-moderation/android-run-2.log) · [Kết quả ViHSD](../../.codex-output/phase4-moderation/vihsd-test.log)

#### ViHSD test sau khi chốt cấu hình

Ngày 29/12/2026, chạy lại đủ 6.680 mẫu ViHSD test ở revision `88e81b36ca376867640dad9df295e0f7d499ab80` với checkpoint `a11680d4d8d3b423cdcd859c0ff7daeebec8620e` và giới hạn 128 token. Kết quả khớp các ma trận trước đó. [Script đánh giá nhãn](../../ai-service/scripts/evaluate_moderation.py) · [Script đánh giá chính sách](../../ai-service/scripts/evaluate_moderation_policy.py)

| Cách tính | Macro-F1 | F1 CLEAN | F1 OFFENSIVE | F1 HATE |
| --- | ---: | ---: | ---: | ---: |
| Nhãn có xác suất cao nhất | 59,94% | 92,61% | 40,69% | 46,53% |
| `auto-v1` với ngưỡng 0,99 / 0,90 / 0,90 | 44,02% | 77,12% | 27,48% | 27,45% |

Ma trận dưới đây có hàng theo nhãn thật `CLEAN`, `OFFENSIVE`, `HATE`. Các cột có cùng thứ tự. Ma trận `auto-v1` thêm cột `UNKNOWN` ở cuối. Các mẫu `UNKNOWN` được tính là bỏ sót của nhãn thật khi tính F1 trên ba nhãn.

- ViSoBERT `[[5270, 161, 117], [221, 177, 46], [342, 88, 258]]`.
- `auto-v1` `[[3567, 36, 43, 1902], [57, 79, 17, 291], [79, 16, 119, 474]]`.

Ở chế độ mặc định, 136/1.132 mẫu vi phạm lọt (12,01%) và 1.981/5.548 mẫu sạch bị giữ (35,71%). Trong 2.667 mẫu `UNKNOWN`, 2.632 có điểm thấp và 35 bị cắt token.

#### Ca kiểm thử LocCoc

Các xác suất lấy từ kết quả ViSoBERT đã lưu trong PostgreSQL khi Android gửi bình luận qua Gateway. Nhãn trong bảng là dự đoán của mô hình.

| Câu thử | P(CLEAN) | P(OFFENSIVE) | P(HATE) | Quyết định |
| --- | ---: | ---: | ---: | --- |
| Ảnh đẹp quá | 0,9920 | 0,0055 | 0,0025 | `CLEAN` |
| Ảnh gì mà phèn vãi. | 0,0550 | 0,9238 | 0,0212 | `OFFENSIVE` |
| Đồ ngu! | 0,0033 | 0,0892 | 0,9075 | `HATE` |
| Ảnh hơi tối, mình chưa thích lắm | 0,9746 | 0,0133 | 0,0120 | `UNKNOWN / LOW_CONFIDENCE` |

#### Khởi động lại để trình bày

1. Khởi động PostgreSQL và Redis cho môi trường demo. Xác nhận Post đã áp dụng migration 004–007. Dùng `POST_DB_DDL_AUTO=validate` để phát hiện schema lệch khi khởi động.
2. Khởi động Auth, User, Post, FastAPI và Gateway với cấu hình demo. FastAPI dùng `MODERATION_MODEL_DIR` trỏ tới checkpoint cục bộ, cùng cấu hình xác thực nội bộ với Post. Giữ `POST_COMMENT_MANUAL_REVIEW_ENABLED=false` để dùng `auto-v1`. [Cấu hình và smoke test FastAPI](../../ai-service/README.md)
3. Chờ Gateway và FastAPI trả 200 từ `/health`. Mở Android với Gateway của demo, dùng tài khoản tác giả gửi “Ảnh đẹp quá”, rồi kiểm tra tài khoản bạn bè thấy bình luận ở chế độ mặc định. Khi cần chạy kịch bản gián đoạn, dừng đúng tiến trình FastAPI demo, kiểm tra `UNKNOWN / AI_UNAVAILABLE`, khởi động lại FastAPI, rồi gửi một bình luận mới.

## Sau khi demo ổn định, chuẩn bị đúng hai nội dung thuyết trình

### 1. Luồng kiểm duyệt

Dùng một bình luận thật để đi từ Flutter → Gateway → Post → AI → Post → PostgreSQL → Flutter. Chỉ ra nơi kiểm tra quyền, nơi AI dự đoán, cách Post áp dụng ngưỡng và kết quả mà tác giả, bạn bè và chủ bài nhìn thấy. Dùng một ví dụ `UNKNOWN` để minh họa trường hợp chưa đủ cơ sở hiển thị.

### 2. Một thuật toán chính · Self-Attention trong ViSoBERT

So sánh “Mày là đồ ngu” và “Đừng gọi người khác là đồ ngu”. Cho xem token thật và ba xác suất của từng câu. Từ biểu diễn token, mô hình tạo Q để truy vấn, K để so khớp và V để lấy thông tin. Mỗi đầu Attention tính `softmax(QKᵀ / √dₖ) V`, kết hợp thông tin từ các vị trí trong câu. ViSoBERT có 12 đầu mỗi tầng, mỗi đầu 64 chiều nên hệ số chia là 8. Đầu phân loại dùng biểu diễn đã có ngữ cảnh để tính ba điểm lớp. Mô hình có thể nhầm câu trích dẫn, vì vậy cần trình bày kết quả thực đo. [Cấu hình ViSoBERT](https://huggingface.co/uitnlp/visobert/blob/main/config.json)

Hoãn bộ 20 notebook, tự viết thuật toán từ đầu, so sánh PhoBERT, thử nhiều hàm loss và giao diện Visualization Lab. Chỉ mở lại thí nghiệm có mục tiêu cụ thể khi kết quả demo cho thấy cần cải thiện.
