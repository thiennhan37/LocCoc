# Kế hoạch cải thiện tìm kiếm ảnh thông minh LocCoc

**Kết quả 14/12/2026** · Đã triển khai mô tả ảnh chạy nền, truy hồi theo nhãn, RRF có trọng số và lọc theo cấu hình thử nghiệm. Chọn hybrid hiện tại làm cấu hình vận hành sau khi kiểm định ngưỡng và lặp lại phép đo trên kho ảnh độc lập. [Báo cáo đánh giá](../../reports/2026-12-14-smart-image-search.md) · [Quy trình tái lập](../../../evaluation/image_search/README.md)

**Kiểm thử trên Pixel 9** · Đã chép 20 ảnh vào thư viện Android, lưu một ảnh qua giao diện LocCoc, xác nhận vector Gemini 768 chiều trong Qdrant và tìm lại bằng `meo`. Đã kiểm tra thêm xếp hạng xe đạp trước ảnh đối chứng qua Gateway thật. Bộ đếm Gemini đạt 100/100 trong lượt thử. [Báo cáo Pixel 9](../../reports/2026-12-14-pixel9-gemini-live.md)

**Trạng thái** · Kế hoạch triển khai và kiểm thử. Đợt đầu thực hiện bộ đánh giá (mục 1), mô tả và nhãn ảnh cùng hệ phân cấp `category`/`subject` (mục 2 và 3.1), rồi xếp hạng lại và hiệu chỉnh cơ chế trả kết quả rỗng (mục 4). Thử nghiệm nhiều cách diễn đạt (mục 3.2–3.3) chạy sau khi có đường cơ sở. Kiểm tra điều kiện về phủ định, số lượng và quan hệ trong ảnh được hoãn.

LocCoc tiếp tục dùng Gemini cho embedding và Qdrant cho tìm kiếm vector. Ảnh đã tải lên là bất biến và người dùng có thể xóa ảnh. PostgreSQL của `post-service` và `MediaWorker` là phương án đề xuất cho tác vụ mô tả chạy nền. Caption của người dùng và mô tả AI được lưu riêng.

## 1. Làm bộ đánh giá và lưu đủ tín hiệu tìm kiếm

### 1.1. Chuẩn bị bộ dữ liệu

- Dùng 200–300 ảnh trong một album của tài khoản kiểm thử. Giữ cố định ảnh, caption, thẻ, địa điểm và ngày chụp giữa các lần đo. Đưa vào những ảnh dễ nhầm như người và tượng, chó và mèo, xe và đường phố, hoa và cây. Trộn caption mô tả đúng, caption cảm xúc và caption có từ khóa dễ gây nhầm.
- Chuẩn bị 80–100 truy vấn có dấu, không dấu, câu dài, truy vấn cụ thể như `xe đạp`, truy vấn nhóm như `xe` và truy vấn không có đáp án. Đề xuất chia khoảng 70% tinh chỉnh và 30% kiểm thử cuối theo **nhóm ý định**. Các cách viết như `xe đạp`, `xe dap` và `ảnh có chiếc xe đạp` phải đi cùng một tập nếu cùng yêu cầu.
- Gán mức liên quan `0` (sai), `1` (liên quan phụ), `2` (đúng chủ thể hoặc đúng yêu cầu chính). Rà toàn bộ album theo từng ý định để có mẫu số cho Recall. Có thể dùng chung đáp án cho các cách diễn đạt tương đương nếu bộ lọc giống nhau. Truy vấn không có đáp án phải được xác nhận trên toàn album trong phạm vi bộ lọc.
- Lưu manifest có phiên bản gồm ID ảnh kiểm thử, nguồn ảnh và metadata. Lưu truy vấn, nhóm ý định, tập dữ liệu, bộ lọc và đáp án. Chạy thử khoảng 20 ảnh trước khi mở rộng. Tái sử dụng phần chuẩn bị ảnh, chờ index và gọi API của các công cụ hiện có. [Script chuẩn bị ảnh](../../../scripts/prepare-moment-evaluation.mjs) · [Script đánh giá embedding](../../../scripts/evaluate-moment-dimension.mjs)

### 1.2. Thay đổi theo thành phần

| Thành phần | Việc cần làm |
|---|---|
| `ai-service` | Truyền `p.score` cùng `assetId` và `assetVersion` trong phản hồi tìm kiếm nội bộ. Giữ thứ tự danh sách Qdrant để phía Java xác định hạng. Kiểm thử trường hợp thiếu điểm hoặc điểm không hợp lệ trong hợp đồng nội bộ. [QdrantService](../../../ai-service/app/services/qdrant_service.py#L83) |
| `post-service` | Mở rộng `MomentAiClient.Hit` để nhận cosine. Ghi dấu vết theo `requestId` gồm ID ảnh, cosine, hạng Qdrant, hạng văn bản, điểm gộp và hạng cuối. Một ảnh có thể có cả hai hạng nguồn. Ghi trạng thái semantic để phân biệt truy xuất thành công với fallback sang văn bản. Bật dấu vết chi tiết cho tài khoản đánh giá trong môi trường kiểm thử. [MomentAiClient](../../../post-service/src/main/java/com/loccoc/post_service/service/MomentAiClient.java#L67) · [MomentService](../../../post-service/src/main/java/com/loccoc/post_service/service/MomentService.java#L99) |
| Script đánh giá | Nhận manifest, tập truy vấn và cấu hình chạy. Gọi `POST /moments/search` qua Gateway, ghép phản hồi với dấu vết theo `requestId` và xuất JSON kết quả từng truy vấn cùng bảng chỉ số. Lưu phiên bản bộ dữ liệu, embedding profile, giới hạn kết quả, chế độ cache và số lượt lỗi. |
| Gateway, Flutter, Qdrant | Xác minh xuyên suốt qua route Moments hiện có. Việc quan sát kết quả chỉ cần sửa hợp đồng nội bộ và công cụ đánh giá. [Route Moments](../../../api-gateway/src/service-routes.ts#L39) |

Dấu vết dùng cho đánh giá chỉ cần ID và tín hiệu xếp hạng. Tránh lưu ảnh, token, vector đầy đủ hoặc truy vấn riêng tư trong log ứng dụng.

### 1.3. Chỉ số và tiêu chí nghiệm thu

| Chỉ số | Cách tính hoặc cách đọc |
|---|---|
| Precision@3 | Số ảnh mức `2` trong ba vị trí đầu chia cho 3. Vị trí trống không được tính là ảnh đúng. |
| Recall@10 | Số ảnh mức `2` trong mười vị trí đầu chia cho tổng số ảnh mức `2` đã gán nhãn cho truy vấn trong phạm vi bộ lọc. |
| nDCG@10 | Dùng mức `0`, `1`, `2` để đo mức ưu tiên ảnh phù hợp ở các vị trí đầu. Chốt công thức gain và cách tổng hợp trước khi chạy đối chứng. |
| Độ bao phủ ứng viên | Đo tỷ lệ ảnh mức `2` trong top 20 hoặc top 50 của từng nhánh và trong hợp các danh sách đã cắt ở cùng độ sâu. |
| Tỷ lệ trả ảnh khi không có đáp án | Số truy vấn đã xác nhận không có đáp án nhưng phản hồi có ít nhất một ảnh, chia cho tổng số truy vấn không có đáp án có phản hồi thành công. Báo lỗi API và fallback riêng. |
| Độ trễ p50/p95 | Đo từ script qua Gateway. Ghi số mẫu và báo riêng cache lạnh, cache đã làm nóng nếu đo cả hai. |

Tổng hợp Precision, Recall và nDCG trên các truy vấn có đáp án đúng theo quy ước đã chốt. Báo theo nhóm truy vấn để thấy kết quả của câu rộng, câu cụ thể, có dấu và không dấu.

1. Kiểm thử hợp đồng Python–Java với điểm cosine, thứ tự nguồn, trường hợp một ảnh đến từ hai nhánh và semantic fallback.
2. Chạy qua Gateway trên album nhỏ. Xác nhận thứ tự kết quả giống nhau khi bật hoặc tắt ghi dấu vết với cùng dữ liệu. Kiểm tra quyền sở hữu, album, địa điểm và ngày chụp.
3. Chạy bộ đầy đủ với embedding profile, giới hạn và điều kiện đo cố định. Lưu báo cáo baseline và dấu vết từng truy vấn.
4. Nghiệm thu khi có thể minh họa được ba tình huống từ dấu vết: ảnh đúng vắng mặt ở cả hai nhánh, ảnh đúng có mặt nhưng tụt hạng sau khi gộp và nhánh semantic không khả dụng.

## 2. Bổ sung mô tả và nhãn nội dung ảnh

### 2.1. Hợp đồng mô tả

Đề xuất Gemini trả mô tả tiếng Việt và các nhãn trong một phản hồi có cấu trúc. Gemini chọn `categories` từ một danh sách mã nhóm nhỏ đã duyệt. `objects` giữ nhãn cụ thể và có thể bắt đầu linh hoạt hơn. Ví dụ:

```json
{
  "description": "Một người đang đạp xe trên đường",
  "objects": ["person", "bicycle"],
  "activities": ["cycling"],
  "scene": ["outdoor", "road"],
  "categories": ["person", "vehicle"]
}
```

Backend kiểm tra kiểu dữ liệu, độ dài, trùng lặp và mã nhóm ngoài danh sách. Giai đoạn đầu có thể thử một số nhóm như `person`, `vehicle` và `animal` theo bộ ảnh và truy vấn đã gán nhãn. Chất lượng nhãn được đo riêng để phát hiện trường hợp Gemini nhận đúng nhãn cụ thể nhưng bỏ sót nhóm bao quát.

Lưu kết quả theo khóa duy nhất **`assetId + descriptionConfigVersion`**. Mỗi phiên bản cấu hình tham chiếu model, prompt, schema và danh sách nhóm đã dùng. Cùng một ảnh có thể có bản mô tả `v1` và `v2` phục vụ so sánh. Đổi cấu hình mô tả chỉ cần chạy lại mô tả và nhãn cho ảnh được chọn. Embedding đã có dùng lại được khi profile embedding giữ nguyên.

### 2.2. Thay đổi theo thành phần

| Thành phần | Việc cần làm |
|---|---|
| `ai-service` | Thêm endpoint nội bộ nhận ảnh, dùng xác thực giữa các service hiện có. Tách luồng gọi Gemini để mô tả khỏi luồng tạo embedding. Kiểm tra đầu ra, giới hạn thời gian và ngân sách riêng, trả lỗi có thể phân loại để worker quyết định thử lại. [Endpoint index hiện tại](../../../ai-service/app/main.py#L170) |
| `post-service` và PostgreSQL | Thêm migration lưu kết quả mô tả. Khi ảnh được kích hoạt, tạo tác vụ `describe_image` bên cạnh `index`. Bao phủ cả luồng Moments và `/posts/photos`. Hàng đợi hiện có ràng buộc duy nhất `post_id + operation`. Bổ sung phạm vi phiên bản cấu hình cho tác vụ mô tả để phân biệt các lần sinh, đồng thời giữ cơ chế chống trùng hiện có của index và xóa. [Tải ảnh Moments](../../../post-service/src/main/java/com/loccoc/post_service/service/MomentService.java#L49) · [Tải ảnh bài đăng](../../../post-service/src/main/java/com/loccoc/post_service/service/PhotoPostService.java#L57) · [Schema hàng đợi](../../../post-service/migrations/002-unified-moments.sql#L24) |
| `MediaWorker` | Trước khi gọi AI, kiểm tra ảnh còn hoạt động và kết quả cùng cấu hình chưa tồn tại. Sau khi gọi AI, kiểm tra lại ảnh và quyền giữ tác vụ trong giao dịch lưu để kết quả đến muộn không được ghi sau khi xóa. Xóa mô tả khi xóa ảnh hoặc tài khoản. Dùng trạng thái, lượt thử lại và giới hạn xử lý riêng cho mô tả để lô ảnh cũ không chiếm hết lượt index và xóa. [MediaWorker](../../../post-service/src/main/java/com/loccoc/post_service/service/MediaWorker.java#L23) · [Xóa tài khoản](../../../post-service/src/main/java/com/loccoc/post_service/service/PostAccounts.java#L41) |
| Công cụ chạy theo lô | Có chế độ xem trước số ảnh cần xử lý. Khi chạy, chỉ tạo tác vụ cho ảnh hoạt động còn thiếu kết quả ở phiên bản cấu hình được chọn. Có thể chạy tiếp sau gián đoạn. Thử trên album đánh giá trước. |
| Gateway, Flutter, Qdrant | Endpoint mô tả chỉ dùng nội bộ. Đọc nhãn từ dữ liệu PostgreSQL để làm phép thử offline. Việc đưa nhãn vào xếp hạng trực tuyến sẽ được quyết định ở các mục sau. |

### 2.3. Kiểm thử và đo giá trị của nhãn

1. **Kiểm thử Python bằng Gemini giả lập.** Bao phủ JSON hợp lệ và sai cấu trúc, mã nhóm ngoài danh sách, timeout và xác thực nội bộ.
2. **Kiểm thử Java và PostgreSQL.** Bao phủ chạy lại sau khi đã lưu kết quả, hai worker cạnh tranh nhận việc, lưu hai cấu hình cho một ảnh, xóa ảnh khi Gemini đang chạy, xóa tài khoản và mô tả lỗi trong khi embedding vẫn thành công. Kiểm tra chạy lô nhiều lần không tạo thêm bản ghi trùng.
3. **Kiểm thử tích hợp.** Mở rộng bộ kiểm thử Moments với provider giả lập để chạy luồng tải ảnh, nhận tác vụ, gọi AI và lưu kết quả. Bộ kiểm thử tích hợp hiện có khởi tạo hạ tầng riêng. [Trình kiểm thử tích hợp Moments](../../../scripts/verify-moments.mjs)
4. **Đánh giá Gemini thật trên album thử nghiệm.** Chạy lô nhỏ trước để đo tỷ lệ sinh thành công, thời gian từ lúc xếp hàng đến lúc có kết quả và số lượt gọi. So nhãn với nhãn do người gán, báo precision/recall theo nhóm. Chấm mô tả theo chủ thể, hành động và chi tiết sai. Khi so `v1` và `v2`, dùng cùng ảnh và giữ cả hai bộ đầu ra.
5. **Đo khả năng tìm thêm ảnh đúng bằng thử nghiệm offline.** Chốt một từ điển truy vấn nhỏ như `xe → vehicle` và `xe đạp → bicycle`. So danh sách ứng viên baseline với danh sách thử nghiệm có thêm nhánh nhãn trong cùng ngân sách ứng viên. Báo độ bao phủ ảnh mức `2`, số ảnh đúng mới, số ảnh đúng bị mất khỏi danh sách ứng viên và số ứng viên sai được thêm ở truy vấn không có đáp án. Tách kết quả cho truy vấn rộng, truy vấn cụ thể và ảnh có caption ít thông tin.

Nếu độ bao phủ tăng, dữ liệu cho thấy nhãn giúp khâu tìm ứng viên. Mức cải thiện Precision@3, nDCG@10 và độ trễ tìm kiếm trực tuyến cần được xác nhận khi đánh giá phương án đưa tín hiệu này vào xếp hạng qua cùng API.

### Thứ tự thực hiện và điểm duyệt

| Thứ tự | Nội dung cần duyệt | Đầu ra trước khi chuyển bước |
|---|---|---|
| 1 | Bộ dữ liệu, quy tắc gán nhãn, cách chia tập và hợp đồng dấu vết | Chạy thử khoảng 20 ảnh và đối chiếu thủ công một số phép tính. |
| 2 | Bản triển khai lưu tín hiệu tìm kiếm | Báo cáo baseline và dấu vết từng nhánh cho mỗi truy vấn. |
| 3 | Schema mô tả, tập nhóm ban đầu, phiên bản cấu hình và hạn mức lô | Luồng chạy nền vượt qua kiểm thử, gồm retry và xóa giữa chừng. |
| 4 | Kết quả Gemini trên album đánh giá | Báo cáo chất lượng nhãn, thay đổi độ bao phủ ứng viên và ví dụ lỗi để chọn `category` và `subject` cho đợt đầu. |

## 3. Nhận diện `category`, `subject` và thử nghiệm truy vấn nhiều cách diễn đạt

### 3.1. Chuẩn hóa category và subject từ dữ liệu ảnh

| Tín hiệu | Ý nghĩa | Ví dụ với ảnh một người đang đạp xe |
|---|---|---|
| `categories` | Các nhóm nội dung bao quát cần dùng khi tìm ảnh. Mỗi nhóm có mã ổn định trong hệ phân cấp. | `person`, `vehicle` |
| `subjects` | Các chủ thể cụ thể và nổi bật trong ảnh. Một ảnh có thể có nhiều chủ thể. | `person`, `bicycle` |
| `objects` | Các đối tượng nhìn thấy, có thể gồm cả chi tiết hậu cảnh. | `person`, `bicycle`, `traffic_sign` nếu thấy biển báo |

- Mở rộng hợp đồng mô tả ở mục 2 để Gemini trả `subjects` cùng mô tả, `objects` và `categories` trong lượt phân tích lúc lập chỉ mục. Đọc dữ liệu đã lưu khi tìm kiếm. Ảnh cũ có mô tả nhưng thiếu `subjects` được đánh dấu thiếu tín hiệu và có thể xử lý lại theo phiên bản cấu hình.
- Duy trì một bảng khái niệm có phiên bản gồm mã chuẩn, quan hệ cha–con và cách gọi tiếng Việt có dấu hoặc không dấu. Bắt đầu từ các nhóm có đủ ảnh đã gán nhãn. Ví dụ, `bicycle` và `car` thuộc nhóm `vehicle`. Nếu `bicycle` là chủ thể hợp lệ, backend có thể suy ra `vehicle`. Với ảnh chỉ nhận diện được nhóm rộng, có thể lưu `vehicle` mà chưa có mã chủ thể cụ thể. Nhãn lạ hoặc mơ hồ chỉ dùng làm dữ liệu mô tả cho đến khi được ánh xạ.
- Ánh xạ truy vấn ngắn về mã chuẩn để tạo tín hiệu truy hồi. `xe` khớp nhóm `vehicle`, còn `xe đạp` và `xe dap` khớp chủ thể `bicycle`. Khớp chính xác chủ thể là một tín hiệu riêng. Khi tìm `xe đạp`, khớp riêng nhóm `vehicle` chỉ là bằng chứng yếu vì cùng nhóm còn có `car`. Khi tìm `xe`, mọi chủ thể con hợp lệ đều có thể đáp ứng. Đối tượng thoáng xuất hiện ở hậu cảnh được tính yếu hơn chủ thể chính.
- Thêm truy hồi theo mô tả AI và mã khái niệm đã lưu trong PostgreSQL ở `post-service`. Tái sử dụng ràng buộc chủ sở hữu và bộ lọc của Moments. Phân biệt hạng của mô tả AI, `category`/`subject` và caption/tags khi ghi dấu vết. Ảnh thiếu nhãn vẫn có thể được tìm thấy qua vector và metadata. [Tìm văn bản hiện tại](../../../post-service/src/main/java/com/loccoc/post_service/service/MomentTextSearch.java) · [Hợp nhất hiện tại](../../../post-service/src/main/java/com/loccoc/post_service/service/MomentService.java)

Kiểm thử chất lượng gán nhãn bằng một tập ảnh đã được người đánh giá gán `category` và `subject` riêng. Báo precision/recall theo mã và xem các trường hợp nhầm đối tượng hậu cảnh thành chủ thể. Kiểm thử ánh xạ có dấu và không dấu, suy mã cha từ mã con, truy vấn rộng trả nhiều chủ thể con, truy vấn cụ thể ưu tiên đúng chủ thể, nhãn lạ và ảnh chưa có mô tả. Dùng các cặp dễ nhầm như `xe đạp`/`ô tô` và `chó`/`mèo`, kể cả khi caption đề cập đối tượng khác nội dung ảnh.

### 3.2. Thử nghiệm thêm câu gốc và diễn đạt bổ sung

Phương án đối chứng giữ nhánh vector ưu tiên bản dịch tiếng Anh và giữ fallback về câu gốc khi dịch lỗi theo luồng hiện tại. Phương án thử nghiệm truy hồi bằng **câu tiếng Việt gốc + bản dịch tiếng Anh**. Một biến thể thứ ba thêm cách diễn đạt tiếng Việt đã duyệt, chỉ khi **toàn bộ truy vấn** sau chuẩn hóa khớp với một mục trong bảng khái niệm. [Đặc tả dịch và fallback](english-query-fuzzy-caption.md)

| Truy vấn | Câu gốc và bản dịch | Diễn đạt bổ sung |
|---|---|---|
| `xe` | `xe` và `vehicle` | `phương tiện đường bộ`, nếu phạm vi `vehicle` trong bảng khái niệm đã được chốt theo nghĩa này |
| `xe đạp` | `xe đạp` và `bicycle` | Chỉ dùng cách gọi tương đương đã duyệt cho `bicycle`. Mã cha `vehicle` vẫn dùng làm tín hiệu nhóm yếu. |
| `hai chiếc xe cạnh nhau` | Giữ nguyên câu gốc và bản dịch đầy đủ | Bỏ qua nhánh bổ sung vì toàn câu không khớp mục nào. Việc kiểm tra quan hệ trên ảnh thuộc đợt sau. |
| `đường phố không có xe` | Giữ nguyên câu gốc và bản dịch đầy đủ | Bỏ qua nhánh bổ sung vì toàn câu không khớp mục nào. Việc kiểm tra phủ định trên ảnh thuộc đợt sau. |

`ai-service` tìm theo từng câu đủ điều kiện trong giới hạn ngân sách hiện tại. Loại bản trùng trước khi gọi embedding, rồi hợp nhất theo `assetId` và giữ hạng từng cách diễn đạt cho đánh giá. Khi thử RRF ở mục 4, tính đóng góp nhánh vector bằng bằng chứng vector mạnh nhất của mỗi ảnh để ba biến thể cùng nguồn không thành ba phiếu độc lập. Khi nhánh bổ sung hết thời gian hoặc ngân sách, tiếp tục với nhánh nền đã hoàn tất và ghi nhận lý do. Giữ hành vi `requireSemantic` và fallback metadata của pipeline hiện tại.

### 3.3. Kiểm thử và quyết định có bật nhánh bổ sung

1. Chạy ba cấu hình trên cùng snapshot ảnh, embedding profile, bộ lọc và số kết quả hiển thị. So `chỉ bản dịch` với `câu gốc + bản dịch` trên toàn tập. So `câu gốc + bản dịch` với `thêm diễn đạt đã duyệt` trên nhóm truy vấn đủ điều kiện. Giữ cùng giới hạn ứng viên tổng sau hợp nhất và ghi lại độ sâu từng lượt truy hồi.
2. Đo độ bao phủ ứng viên, Precision@3, nDCG@10, p50/p95 qua Gateway, số lượt dịch, embedding và gọi Qdrant mỗi truy vấn. Nếu có số liệu tính phí, quy đổi chi phí tăng thêm trên 1.000 lượt tìm. Ghi lỗi, fallback, trạng thái cache và số truy vấn đủ điều kiện. Báo riêng truy vấn nhóm, chủ thể cụ thể, có dấu, không dấu và không có đáp án.
3. Kiểm thử diện hẹp cho đối chứng gồm toàn câu mới được mở rộng, câu chứa `xe` nhưng không nằm trong bảng không sinh thêm nhánh, loại bản trùng, hợp nhất một ảnh chỉ một lần, hết ngân sách, timeout và lỗi bản dịch.
4. Chốt giới hạn độ trễ và ngân sách trên tập validation trước khi chạy tập kiểm thử giữ lại. Chỉ bật từng nhánh khi phép đối chứng cho thấy chất lượng tăng trong giới hạn đã chốt. Nếu chưa đạt, tiếp tục dùng cấu hình đã được xác nhận ở đợt đầu.

## 4. Xếp hạng lại và quyết định trả kết quả

### 4.1. Hợp nhất và chấm điểm ứng viên

> Truy hồi theo embedding ảnh, mô tả AI, `category`/`subject` và caption/tags → hợp nhất theo ảnh → xếp hạng lại → loại kết quả yếu → kiểm tra lại quyền và trạng thái → trả ảnh.

Truy hồi ngay trong phạm vi tài khoản và bộ lọc. Trước khi trả ảnh, `post-service` đọc lại trạng thái từ PostgreSQL để xác thực chủ sở hữu, bộ lọc, trạng thái xóa và phiên bản index cho kết quả vector. Áp dụng giới hạn kết quả sau bước kiểm tra cuối để ứng viên đã xóa hoặc không còn quyền không chiếm vị trí trả về. Tiếp tục dùng `POST /moments/search`, Qdrant và embedding profile hiện tại. [Luồng `MomentService.search`](../../../post-service/src/main/java/com/loccoc/post_service/service/MomentService.java)

| Nguồn | Tín hiệu xếp hạng |
|---|---|
| Image embedding | Hạng vector và cosine để quan sát hoặc dùng làm đặc trưng cho mô hình học. |
| Mô tả AI | Mức khớp với nội dung hình ảnh, tách khỏi caption của người dùng. |
| Subject và category | Khớp đúng chủ thể, khớp nhóm hoặc nhóm cha, và phân biệt chủ thể chính với đối tượng phụ. |
| Caption và tags | Mức khớp văn bản do người dùng cung cấp. |
| Bất đồng hoặc thiếu tín hiệu | Ví dụ caption khớp `xe đạp` nhưng subject đã nhận diện là `car`. Lưu riêng trường hợp ảnh chưa có nhãn để phân biệt với trường hợp có bằng chứng khác nhau. |

1. **Đợt đầu dùng RRF có trọng số.** Với mỗi nguồn, cộng `trọng số / (k + hạng)` cho ứng viên có mặt trong danh sách nguồn. Chọn trọng số trên validation. Gom hoặc giới hạn đóng góp của mô tả AI và các nhãn đi cùng một lần sinh để tránh cộng lặp bằng chứng. Kiểm tra trường hợp caption khớp mạnh nhưng cả vector lẫn subject yếu. Giữ quy tắc phá hòa ổn định theo ID để tái lập phép đo.
2. **Thử logistic regression khi có đủ nhãn.** Dùng các cặp truy vấn–ảnh đã gán nhãn ở mục 1. Với tiêu chí ảnh đáp ứng ý định chính, dùng mức `2` làm nhãn dương, mức `0` và `1` làm nhãn âm. Dùng hạng, cosine, loại khớp nhãn và tín hiệu bất đồng làm đặc trưng. So với RRF trên cùng danh sách ứng viên và cùng tập kiểm thử. Dùng nhóm ý định tách biệt để huấn luyện, tinh chỉnh và kiểm thử, tránh học từ biến thể của truy vấn đã có trong tập kiểm thử.
3. **Vision reranker là phép đối chứng tùy chọn sau đợt đầu.** Giới hạn ở top 10–20 ảnh trên bộ đánh giá được phép sử dụng. Đo chênh lệch chất lượng, chi phí và độ trễ so với RRF hoặc mô hình nhỏ. Chỉ xem xét đưa vào luồng thường khi phép đo cho thấy lợi ích tương xứng. Bản triển khai đầu dùng dữ liệu ảnh đã lập chỉ mục, không gửi ảnh sang Gemini trong từng lượt tìm kiếm để xếp hạng.

### 4.2. Hiệu chỉnh cơ chế trả kết quả rỗng

- Trên validation, chọn ngưỡng cho điểm hoặc tín hiệu chấp nhận **sau khi hợp nhất và xếp hạng**. Đo đồng thời tỷ lệ truy vấn không có đáp án vẫn trả ảnh và tỷ lệ truy vấn có đáp án bị trả rỗng. Chốt giới hạn của hai chỉ số trước khi mở tập test. Đánh giá riêng chế độ hybrid, metadata-only và ảnh thiếu nhãn. Nếu thiếu mẫu để hiệu chỉnh một chế độ, giữ hành vi đã xác nhận cho chế độ đó.
- Qdrant có `score_threshold` để lọc theo điểm của riêng lượt truy hồi vector. Mặc định như cosine `0.7` sẽ không sửa được thứ hạng khi ảnh sai đang đứng trên ảnh đúng. Chọn ngưỡng chấp nhận bằng số liệu của pipeline đã xếp hạng lại và đo độ bao phủ trước khi áp dụng bất kỳ ngưỡng nào ở tầng vector. [Tài liệu Qdrant về lọc theo điểm](https://qdrant.tech/documentation/search/search/#filtering-results-by-score)
- Nếu không có ảnh đủ bằng chứng hoặc không còn ảnh hợp lệ sau kiểm tra cuối, trả `items: []` qua hợp đồng hiện tại. Giữ `mode`, `semanticStatus` và hành vi lỗi của `requireSemantic` để phân biệt lượt truy hồi gặp sự cố với lượt chạy thành công nhưng không tìm được ảnh phù hợp. Ghi lý do loại trong dấu vết nội bộ phục vụ đánh giá.

### 4.3. Đối chứng và trình tự triển khai

| Phiên bản | Cấu hình | Phép so sánh |
|---|---|---|
| A | Vector với câu tiếng Việt gốc | Đường cơ sở chỉ dùng truy vấn tiếng Việt. |
| B | Pipeline hybrid hiện tại | Đường cơ sở vận hành để so các thay đổi kế tiếp. |
| C | B + mô tả AI và nhãn `category`/`subject` | So với B để đo đóng góp của biểu diễn nội dung. |
| E₀ | C + xếp hạng lại và loại kết quả yếu | So với C để đo phạm vi đợt đầu, khi vẫn dùng cách truy hồi truy vấn hiện tại. |
| D | C + truy vấn nhiều cách diễn đạt | Chạy sau đường cơ sở. So với C và các biến thể ở mục 3.3 để đo đóng góp của từng câu. |
| E | D + xếp hạng lại và loại kết quả yếu | So với D để đánh giá xếp hạng và trả rỗng sau khi đã thêm nhiều cách diễn đạt. So thêm với E₀ để xác nhận lợi ích của nhiều cách diễn đạt trên đầu ra cuối. |

Với E₀ và E, đo từng cấu hình khi tắt và khi bật loại kết quả yếu để tách tác động của xếp hạng khỏi tác động của ngưỡng. Dùng cùng manifest, nhãn, bộ lọc, giới hạn đầu ra, cách xử lý fallback và điều kiện cache. Chỉ tinh chỉnh trên validation, lưu cấu hình trước khi chạy tập kiểm thử giữ lại. Báo cả nhóm được cải thiện, nhóm bị giảm chất lượng và trường hợp ảnh đúng có trong danh sách ứng viên nhưng bị hạ hạng hoặc bị loại.

1. **Unit test.** Xác nhận ảnh đến từ nhiều nhánh chỉ xuất hiện một lần, khớp subject cụ thể và khớp nhóm rộng được xử lý đúng, trọng số RRF và hạng hòa tái lập được, thiếu nhãn khác với bất đồng, và các trường hợp ngay trên/dưới ngưỡng trả đúng kết quả.
2. **Kiểm thử tích hợp qua Gateway.** Dùng album nhỏ và provider giả lập. Bao phủ ảnh chưa có mô tả, semantic fallback, truy vấn không có đáp án, bộ lọc album/địa điểm/ngày, ứng viên khác chủ hoặc bị xóa trước khi trả và index cũ. Kiểm tra MobileApp hiển thị được danh sách rỗng từ hợp đồng hiện có. [Trình kiểm thử tích hợp Moments](../../../scripts/verify-moments.mjs)
3. **Đo đợt đầu theo thứ tự bộ đánh giá → B → C → E₀.** Chạy thêm A để báo cáo đường cơ sở tiếng Việt. So nDCG@10, Precision@3, Recall@10, độ bao phủ ứng viên, tỷ lệ trả ảnh sai khi không có đáp án, tỷ lệ trả rỗng khi có đáp án, p95 và số lượt gọi dịch vụ. Nghiệm thu E₀ khi đạt mục tiêu chất lượng và giới hạn đã chốt trên tập giữ lại, đồng thời các ca kiểm thử quyền và bộ lọc đều đạt.
4. **Đo nhiều cách diễn đạt sau đường cơ sở.** Chạy D và E với cấu hình đã chốt. Ghi phép so sánh theo nhóm truy vấn và quyết định nhánh nào đáng bật dựa trên kết quả đo. Giữ Qdrant và dimension hiện tại trong toàn bộ phép thử để kết quả phản ánh các thay đổi về truy vấn, biểu diễn nội dung và xếp hạng.
