# Prompt: Triển khai và đánh giá Adamic–Adar cho LocCoc

Bạn là Senior Software Architect và Full-Stack Security Engineer của dự án
LocCoc tại `D:\PTPM_HDV\LocCoc`. Hãy tự thực hiện khảo sát, thiết kế, lập trình,
kiểm thử, phân tích kết quả và đề xuất phương án đề xuất bạn bè phù hợp nhất.
Đọc toàn bộ prompt trước khi làm. Tôi cho phép thực hiện các thay đổi mã nguồn,
tài liệu và thử nghiệm cục bộ cần thiết trong phạm vi dưới đây. Hãy hoàn thành
công việc có thể thực hiện, không chỉ trả lời bằng kế hoạch.

## 1. Mục tiêu và phạm vi

Tôi muốn ứng dụng sử dụng Adamic–Adar với bằng chứng kỹ thuật có thể kiểm chứng,
phù hợp để trình bày trong môn Phát triển các hệ thống thông minh. Uy tín phải
đến từ thuật toán được mô tả đúng, triển khai đúng, số liệu tái lập được và cách
diễn giải trung thực. Không mặc định tên thuật toán có nghiên cứu đồng nghĩa
hiệu quả cao hơn trên mọi dữ liệu.

Hãy tìm phương án cân bằng giữa chất lượng xếp hạng, phạm vi phục vụ, độ trễ,
chi phí vận hành, quyền riêng tư và độ phức tạp triển khai. Thực hiện phương án
được bằng chứng ủng hộ trong mã nguồn. Nếu chưa đủ điều kiện bật mặc định,
hoàn thiện phần triển khai thử nghiệm có thể chọn được và giải thích điều còn
thiếu. Không buộc kết luận Adamic–Adar thắng để đáp ứng mong muốn của tôi.

Phạm vi chính là `user-service` và bộ đánh giá đề xuất bạn bè. Không mở rộng
sang tìm kiếm ảnh, Gemini, GNN, sở thích, danh bạ hoặc đào tạo mô hình mới.

## 2. Kiểm tra hiện trạng trước khi sửa

Đọc `AGENTS.md`, các hướng dẫn áp dụng trong thư mục con và rules/skills thực
sự có trên đĩa. Nếu đường dẫn `.agents/rules/` hoặc `.agents/skills/` không tồn
tại, ghi nhận và tiếp tục theo hướng dẫn hiện có; không giả định đã đọc chúng.
Kiểm tra Git, bảo toàn các thay đổi chưa commit của tôi và của các lượt trước.

Đọc ít nhất:

- `user-service/src/discovery/graph.client.ts` và các test liên quan.
- `discovery.runtime.ts`, `discovery.service.ts`, `discovery.repository.ts`
  trong cùng thư mục; các test tích hợp discovery/social liên quan.
- `docs/specs/user/smart-friend-discovery.md`.
- `docs/specs/user/smart-discovery-operations.md`.
- `docs/adr/ADR-025-offline-friend-recommendation-evaluation.md`.
- `docs/specs/user/friend-recommendation-evaluation.md`.
- `evaluation/friend_recommendation/`, `scripts/evaluate-friends.mjs`.
- `scripts/verify-discovery-e2e.mjs` và cấu hình timeout/cache hiện có.
- `docs/reports/2026-12-13-friend-recommendation-snap.*`.

Xác nhận lại thực tế bằng source, không chỉ dựa vào mô tả sau:

- LocCoc hiện ưu tiên ứng viên hai bước theo số bạn chung; chỉ bổ sung ba
  bước nếu chưa đủ 500; nhóm ba bước xếp theo số đường kết nối.
- Adamic–Adar mới có trong benchmark, chưa nằm trong thuật toán ứng dụng.
- Benchmark cũ chỉ xếp lại tập 500 ứng viên của cách hiện tại. Nhóm chỉ có
  đường ba bước nhận điểm AA bằng 0 và được phân thứ tự bằng UUID.
- Cả ba lần chia cũ dùng cùng đồ thị Facebook; không phải ba bộ dữ liệu độc lập.
- Kết quả cũ là phép khôi phục cạnh bị ẩn, không phải tỷ lệ chấp nhận lời mời.

Đầu ra bước này: tóm tắt hiện trạng, giới hạn bằng chứng và checklist thực thi.
Viết/cập nhật technical spec và ADR trước khi code tính năng.

## 3. Các phương án bắt buộc phải so sánh

Giữ nguyên các bản thuật toán cũ để có thể tái hiện báo cáo cũ. Thêm tên và
phiên bản riêng cho các phương án mới; không ghi đè ý nghĩa `adamic_adar` cũ.

### B0 — Đối chứng production hiện tại

Hai bước theo Common Neighbors, bổ sung ba bước theo số đường kết nối, tối đa
500, tie-break UUID cố định. Mô phỏng đúng hành vi source đang kiểm tra.

### B1 — Bản AA đã có trong benchmark

Lấy 500 ứng viên của B0 rồi xếp lại hoàn toàn theo AA; điểm 0 tie theo UUID.
Giữ bản này để so với kết quả lịch sử và làm rõ hạn chế của nhóm ba bước.

### B2 — AA kết hợp ba bước trên cùng tập ứng viên

Dùng đúng tập ứng viên B0. Trong nhóm hai bước, xếp theo AA; nhóm chỉ có ba
bước đứng sau và xếp theo số đường ba bước. Không cộng AA với số đường ba
bước thành một điểm vì hai đại lượng có thang đo khác nhau.

### B3 — AA quyết định chọn ứng viên ngay từ đầu

Tạo tập ứng viên hai bước hợp lệ, tính AA trước khi chọn tối đa 500, rồi bổ
sung nhóm ba bước nếu còn chỗ. Nhóm ba bước vẫn xếp theo số đường kết nối.
Đối chiếu với B2 để đo tác động của việc giới hạn 500 trước/sau AA.

Không được gọi bản cắt trước 500 theo Common Neighbors là B3. Nếu phải giới
hạn duyệt vì hiệu năng, mô tả rõ phép gần đúng, đo tỷ lệ bỏ sót và đặt tên riêng.

### B4 — AA chỉ dùng nhóm hai bước

Không bổ sung ba bước. Dùng như phép loại bỏ thành phần để đánh giá việc bổ
sung ba bước có cải thiện coverage/Recall hay chủ yếu thêm kết quả không khớp.

Giữ đối chứng ngẫu nhiên toàn cục và trong tập ứng viên. Có thể giữ Jaccard
đã có để tham khảo nhưng không cần mở rộng thêm nhiều thuật toán.

## 4. Định nghĩa chính xác điểm và điều kiện hợp lệ

AA(u,v) = tổng `1 / ln(degree(w))` với mọi `w` là bạn chung duy nhất của u,v.
Dùng log tự nhiên, đếm DISTINCT người bạn chung và DISTINCT bạn trong degree;
đồ thị quan hệ bạn bè được hiểu là vô hướng.

Trước khi triển khai, chốt bằng tài liệu:

- Đồ thị nào dùng để tính degree(w), và áp dụng quy tắc active/deleted,
  mutualVisibility/block đối với nút trung gian và hàng xóm như thế nào.
- Việc lọc ứng viên đầu ra khác với việc xác định tập hàng xóm dùng tính AA.
  Không tự áp mọi quy tắc recommendable của đích lên nút trung gian.
- Phân biệt AA chuẩn trên đồ thị đã xác định với biến thể có lọc quyền riêng
  tư; nếu sửa công thức/ngữ nghĩa, đặt tên và giải thích rõ biến thể.
- Phép so sánh NumPy, bộ tham chiếu độc lập và Cypher phải dùng cùng đồ thị,
  cùng degree, cùng tập ứng viên và quy tắc tie-break.

Trên đồ thị đơn không self-loop, bạn chung giữa hai nút khác nhau có degree
ít nhất 2. Nếu dữ liệu trả degree 0/1, tìm nguyên nhân hoặc quy tắc lọc không
nhất quán. Không âm thầm dùng `max(degree,2)` để che lỗi hoặc đổi công thức.
Không để NaN/Infinity, cộng trùng do JOIN hoặc đếm cạnh hai lần.

Người chỉ có đường ba bước không có bạn chung nên AA = 0. Người vừa có đường
hai bước vừa có đường ba bước thuộc nhóm hai bước, không xuất hiện hai lần.
Không diễn giải điểm AA thành phần trăm xác suất kết bạn.

Giữ nguyên contract chặn, account status, privacy, pending request, dismiss,
reject/cancel/unfriend cooldown và kiểm tra PostgreSQL cuối cùng. Bảo vệ cả
định danh, số lượng và lời giải thích về bạn chung theo contract hiện hành.

## 5. Tổ chức triển khai trong ứng dụng

- Giữ kiến trúc Controller → Service → Repository/Graph adapter, strict typing.
- Tính đề xuất ở luồng refresh nền hiện có; không chuyển sang duyệt đồ thị
  nặng đồng bộ mỗi lần người dùng mở danh sách.
- Dùng Cypher tham số hóa. Tránh truy vấn degree riêng lẻ cho mỗi ứng viên;
  khảo sát kế hoạch truy vấn và reuse degree trong phạm vi tính toán phù hợp.
- Nếu cache/materialize degree, định nghĩa cập nhật khi kết bạn, hủy bạn,
  block, thay trạng thái, replay sự kiện; kiểm tra tính nhất quán và rollback.
  Ưu tiên giải pháp đơn giản nếu đáp ứng ngân sách hiệu năng.
- Giữ giới hạn truy vấn, timeout, queue/lease, giới hạn concurrency, freshness,
  final hydration và các trạng thái cold_start/preparing/maintenance hiện có.
- Cần cách chọn lại thuật toán đối chứng để rollback. Chọn cấu hình tối thiểu
  phù hợp dự án; không thêm hệ thống feature flag phức tạp nếu không cần.
- Version thuật toán/cache để không phục vụ nhầm danh sách cũ hoặc cho worker
  phiên bản cũ ghi đè kết quả phiên bản mới. Kiểm tra cursor/session snapshot
  hiện có khi chuyển phiên bản; không flush toàn bộ Redis hay xóa dữ liệu khác.
- Không thêm API công khai nếu không cần. Nếu thật sự đổi API, cập nhật gateway
  và contract/test tương ứng theo AGENTS.md.

## 6. Thiết kế đánh giá trước khi xem kết quả mới

Ghi protocol và tiêu chí lựa chọn trước khi chạy. Kết quả cũ đã được dùng để
chọn hướng AA nên xem là bằng chứng thăm dò. Không gọi lại những mẫu đã xem
nhiều lần là bộ kiểm thử độc lập hoàn toàn.

### Dữ liệu và cách chia

- Dùng SNAP ego-Facebook đã tải: 4.039 nút, 88.234 cạnh. Kiểm tra hash đã pin,
  dữ liệu trùng/self-loop, nguồn, citation và thông tin quyền sử dụng.
- Không phát hành raw dataset kèm Git. Không gửi đồ thị/danh tính lên Gemini.
- Dùng 80% cạnh làm đầu vào, 20% ẩn làm đáp án. Xóa đáp án ở cả hai chiều
  trước mọi phép tạo ứng viên, tính degree, tính AA và cache kết quả.
- Đăng ký trước 5 seed bổ sung: 3101, 3102, 3103, 3104, 3105. Chạy mọi phương
  án trên cùng các split và cùng tập người dùng. Giữ ba seed cũ để tái hiện.
- Seed mới trên cùng đồ thị chỉ đo độ ổn định theo phân hoạch, không chứng
  minh khả năng khái quát sang mạng người dùng mới.
- Nếu khả thi, thêm một đồ thị bạn bè vô hướng công khai độc lập, có nguồn
  và điều kiện sử dụng phù hợp; chốt lựa chọn trước khi xem điểm. Không gọi
  các ego-network chồng lặp từ cùng nguồn là dữ liệu độc lập mà không kiểm tra.
  Nếu chưa có dữ liệu thứ hai, vẫn hoàn thành phần còn lại và giới hạn kết luận.
- Không dùng đáp án để chọn ứng viên hoặc tùy chỉnh tham số cho đẹp điểm.
  Nếu cần điều chỉnh, dùng tập phát triển riêng và giữ bộ đánh giá cuối cố định.
- Đánh giá toàn bộ người có cạnh bị ẩn, gồm người bị cô lập sau chia. Ghi riêng
  người không có đáp án. Không chỉ lấy người dễ dự đoán hoặc có nhiều bạn.
- Ngoài bảng trung bình, phân tích nhóm degree 0, 1–5, 6–20, 21–100, 101+;
  nhóm có dưới 10 ứng viên hai bước; nhóm trên 500 ứng viên hai bước; nhóm
  có ba bước thực sự góp vào top K. Báo số mẫu của từng nhóm.

### Chỉ số bắt buộc

Với K = 5, 10, 20, báo Precision@K, Recall@K, nDCG@K, HitRate@K,
coverage có ít nhất một đề xuất và tỷ lệ đủ K đề xuất. Báo candidate Recall@500
và số ứng viên thực tế. Tách truy hồi ứng viên khỏi xếp hạng.

- Precision chia cho K kể cả danh sách thiếu; Recall chia cho tất cả đáp án
  của người đó. nDCG dùng toàn bộ đáp án để xác định thứ hạng lý tưởng.
- Macro theo người dùng là kết quả chính; nói rõ cách tổng hợp giữa các seed.
- Báo mean, sample stddev, min/max, chênh lệch tuyệt đối theo điểm phần trăm,
  và các trường hợp giảm chất lượng; không chỉ công bố phương án thắng.
- Số cạnh khớp ở từng vị trí/nhóm ba bước cần được phân tích, không coi mọi
  kết quả chưa khớp là quan hệ người dùng chắc chắn không muốn tạo.
- So sánh paired trên cùng người/split; nếu dùng bootstrap thì nêu giả định
  và sự phụ thuộc giữa người trong đồ thị. Không xem các seed/người là toàn bộ
  mẫu độc lập để tuyên bố ý nghĩa thống kê quá mức.
- Thời gian NumPy không được dùng thay cho thời gian Neo4j hoặc API.

## 7. Kiểm thử tính đúng và tích hợp

Viết test có khả năng phát hiện lỗi thực sự, gồm:

1. Tính AA bằng tay trên đồ thị nhỏ; ứng viên có ít bạn chung hơn nhưng điểm
   AA cao hơn phải có thể được xếp trước.
2. So với bộ tham chiếu độc lập: ưu tiên NetworkX AA trên đồ thị đơn, kiểm tra
   phiên bản/thư viện và pin dependency trong môi trường đánh giá riêng nếu
   thêm mới. Không dùng lại cùng hàm đang kiểm thử làm oracle.
3. So sánh điểm NumPy với Cypher bằng sai số số thực đã chốt; so sánh top-K,
   tập ứng viên, ưu tiên hai bước và tie-break ổn định khi điểm bằng nhau.
4. Kiểm tra 0 bạn, 1 bạn, chỉ có nhóm ba bước, đồ thị rời rạc, chu trình, hub,
   ứng viên có cả hai/ba bước, self-loop/duplicate và degree không hợp lệ.
5. Fixture trên 500 ứng viên có trường hợp một người bị CN loại nhưng AA
   đáng lẽ chọn; test phải phân biệt được B2 và B3.
6. Kiểm tra block hai chiều, privacy của đích/nút trung gian, suspended/deleted,
   pending hai chiều, cooldown và mutation sau khi cache đã được tạo.
7. Kiểm tra cache/version, refresh queue, stale worker, expiry và rollback.
8. Chạy test discovery/social hiện có và build/typecheck phù hợp thay đổi.

Tạo Neo4j/container và dữ liệu fixture trong môi trường cô lập. Dùng database,
container, Redis prefix, Kafka topic riêng khi cần; không sửa/xóa dữ liệu thật,
không đọc/ghi lại secrets để tiện chạy. Test tích hợp cần gọi GraphClient thật
và Cypher thật, không chỉ mock query rồi khẳng định Neo4j đã được kiểm chứng.

Nếu Docker/Neo4j chưa sẵn sàng, kiểm tra khả năng khởi động môi trường thử trong
quyền được cấp. Nếu vẫn bị chặn, hoàn thành benchmark/test độc lập và test
integration có thể tái chạy; ghi rõ blocked/skipped, không đánh dấu PASS.
Không bật mặc định phương án chưa qua kiểm tra Neo4j bắt buộc.

## 8. Đánh giá hiệu năng

Đo đối chứng và phương án mới trên cùng môi trường, cùng đồ thị đầu vào,
cùng workload gồm người ít bạn, trung bình, hub và nhóm trên 500 ứng viên.

- Đo thời gian truy vấn/tính ứng viên Neo4j: p50/p95, cold/warm, lỗi/timeout.
  Đo riêng truy vấn hai bước, bổ sung ba bước và tổng refresh nếu khả thi.
- Đo endpoint danh sách với cache sẵn, cache miss và đang refresh bằng môi
  trường tích hợp; báo rõ response preparing khác với hoàn tất tính đề xuất.
- Ghi số query, số lần đo, warmup, concurrency, phiên bản, tài nguyên phần
  cứng/container và nguồn số liệu. Thu tối thiểu 100 phép đo warm mỗi workload
  chính nếu môi trường cho phép, cold tối thiểu 10; không bịa p95 từ ít mẫu.
- Kiểm tra giới hạn server/client timeout và lease đang dùng. Không tăng
  timeout/quota để che thuật toán chậm hoặc đổi môi trường giữa hai phương án.
- Dữ liệu giả chỉ dùng kiểm tra tải/tình huống biên, ghi nhãn rõ; không gộp
  thành dữ liệu thực để tính chất lượng.

## 9. Tiêu chí lựa chọn và quyết định bật mặc định

Các mốc dưới đây là quy tắc kỹ thuật ban đầu cho dự án, không phải tiêu chuẩn
khoa học phổ quát. Ghi chúng vào spec trước khi đo, không sửa sau khi thấy điểm
để hợp thức hóa một phương án. Có thể phân tích độ nhạy với mốc khác nhưng phải
giữ nguyên kết luận theo mốc đã đăng ký.

### Điều kiện bắt buộc

- Test tính đúng công thức, policy và source/Cypher equivalence phải đạt.
- Không có lỗi quyền truy cập/phơi bày thông tin qua API, dữ liệu giải thích,
  count hoặc cache; không có NaN/Infinity/duplicate đề xuất.
- Có đường rollback đã test; cache/worker phiên bản khác không trộn kết quả.
- Có đủ artifact để tái lập. Những kiểm tra chưa chạy phải ghi đúng trạng thái.

### Chất lượng so với B0 trên năm split mới

- nDCG@10 trung bình tăng ít nhất 0,01.
- Precision@10 và Recall@10 trung bình không giảm quá 0,5 điểm phần trăm mỗi chỉ số.
- Candidate recall@500 và coverage đủ 10 không giảm quá 0,5 điểm phần trăm.
- nDCG@10 cao hơn B0 trên ít nhất 4/5 split. Báo riêng kết quả từng nhóm;
  giảm trên 2 điểm phần trăm về Recall@10 hoặc coverage trong nhóm có ít nhất
  100 người/split phải được điều tra và nêu trade-off, không che trong trung bình.
- Những nhóm nhỏ hơn vẫn báo đầy đủ, nhưng không kết luận mạnh từ ít mẫu.

### Hiệu năng và độ phức tạp

- p95 truy vấn/tính ứng viên không quá 1,2 lần B0 và nằm trong ngân sách timeout
  thực tế. p95 endpoint cache sẵn không quá 1,1 lần B0. Báo số mẫu/error count.
- Nếu mốc tương đối thiếu ý nghĩa do phép đo quá ngắn/nhiễu, báo độ phân giải,
  giá trị tuyệt đối và đo lại; không tự tuyên bố đạt từ số liệu không tin cậy.
- Không bỏ qua timeout ở hub, tăng bộ nhớ không kiểm soát hoặc tồn đọng refresh.
- Nếu B2 và B3 có chất lượng tương đương trong biến thiên đo được, ưu tiên bản
  đơn giản, nhanh và dễ bảo trì; ghi rõ đây là đánh đổi kỹ thuật.

Chọn mặc định chỉ khi qua điều kiện bắt buộc và các mốc trên. Nếu không đạt,
giữ B0 mặc định, hoàn thiện lựa chọn AA thử nghiệm và nêu việc cần làm tiếp.
Nếu không có bộ dữ liệu độc lập, có thể đánh giá khả năng dùng cục bộ trong
đồ án theo các mốc, nhưng chưa tuyên bố độ chính xác tổng quát/production-ready.

## 10. Phạm vi tự chủ và an toàn vận hành

Hãy tự thực hiện sửa source, viết spec/ADR/test, tải dữ liệu công khai đúng
nguồn, build, benchmark và tạo môi trường thử cô lập khi được môi trường cho
phép. Không dừng ở kế hoạch hoặc liên tục hỏi lại các lựa chọn kỹ thuật thường
quy đã được prompt này giao cho bạn.

Không commit/push, triển khai lên hệ thống đang dùng, restart service đang phục
vụ, sửa secrets, tạo người dùng Facebook giả trong database LocCoc thật hoặc
phát hành báo cáo ra ngoài. Việc bật mặc định trong source sau khi đạt gate
khác với deploy lên runtime đang chạy; báo rõ hai trạng thái.

Nếu thiếu hạ tầng/quyền bắt buộc, ghi rõ bằng chứng và phần bị chặn, tiếp tục
phần độc lập. Không dùng dữ liệu/môi trường thật thay thế cho test cô lập.

## 11. Sản phẩm bàn giao

1. Source triển khai phương án được chọn, baseline/rollback và config cần thiết.
2. ADR/spec mô tả công thức, degree, ứng viên, nhóm ba bước, policy và cache.
3. Test và lệnh tái chạy từ repository root; dependency/môi trường có phiên bản.
4. Kết quả CSV/JSON theo seed, phương án, K và nhóm; biểu đồ có nhãn rõ ràng.
5. Manifest hash dữ liệu, split, source/config, tham số và môi trường. Raw dữ
   liệu công khai và output chi tiết giữ ở nơi Git ignored như thiết kế hiện có.
6. Báo cáo tiếng Việt trong `docs/reports/`, cập nhật `PROJECT_CONTEXT.md`.
7. Kế hoạch rollout/rollback và backlog đo hành vi thật: impression, gửi lời
   mời, chấp nhận, dismiss; chưa bật thu thập dữ liệu mới ngoài phạm vi được giao.

Báo cáo cần giải thích cho người đọc không chuyên: đồ thị, cạnh ẩn, hai/ba
bước, 500 ứng viên khác top 10 như thế nào, Precision/Recall/HitRate/nDCG,
và vì sao các chỉ số không phải xác suất kết bạn. Có một ví dụ tính AA bằng tay.

Kết luận cuối phải trả lời:

- Phương án nào tốt nhất trong những phương án đã kiểm tra, theo tiêu chí nào?
- AA được dùng trước hay sau giới hạn 500? Nhóm ba bước được xử lý ra sao?
- Cải thiện bao nhiêu, mất gì, nhóm nào còn yếu và giới hạn bằng chứng là gì?
- Phần nào chạy bằng NumPy, phần nào đã chạy Neo4j/API thật?
- Đã sửa source/bật mặc định/chạy runtime đến đâu? Còn điều gì bị chặn?
- Với đồ án hiện tại nên triển khai gì; trước sử dụng rộng rãi cần thêm gì?

Đối chiếu nguồn thuật toán chính thống và ghi citation, ví dụ:

- https://networkx.org/documentation/stable/reference/algorithms/generated/networkx.algorithms.link_prediction.adamic_adar_index.html
- https://www.cs.cornell.edu/home/kleinber/link-pred.pdf
- https://snap.stanford.edu/data/egonets-Facebook.html

Không dùng các câu như “chính xác 90%”, “thuật toán chuẩn nên chắc chắn tốt”
hoặc “đã kiểm chứng production” khi dữ liệu chưa hỗ trợ. Không tự suy rằng một
người có ít kết nối thì đáng tin cậy hơn; AA chỉ mô hình hóa tính đặc trưng của
kết nối chung, không đánh giá nhân cách hoặc mức độ uy tín của người dùng.
