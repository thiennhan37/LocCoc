# Tích hợp và nghiệm thu ViSoBERT epoch 7 cho bình luận LocCoc

**Mô hình chính cho demo là LocCoc-HSD v1.0, epoch 7 của lượt `visobert-local-10e-01`.** Mục tiêu là chứng minh một bình luận đi từ Flutter đến đúng người xem, truy được quyết định về đúng mô hình và có đủ số liệu để viết báo cáo. Epoch 3 chỉ dùng để đối chiếu ngoại tuyến.

**Nghiệm thu ngày 30/12/2026** dùng epoch 7 và `auto-v2`. Hai lượt Android ngày 29/12 thuộc cấu hình trước đó. [Kết quả nghiệm thu epoch 7](../../specs/comment-moderation-v3.md#nghiệm-thu-epoch-7) và hồ sơ cục bộ `D:\PTPM_HDV\models\loccoc-hsd-v1.0\reports\visobert-local-10e-01\demo-e07-20261230-175348-973\report\index.md` tách riêng từng lần chạy, kể cả lần lỗi. Các lệnh bên dưới tương ứng với mã nguồn tại thời điểm nghiệm thu. [Hướng dẫn chạy v1.2 epoch 2 hiện tại](../../../ai-service/README.md#kiểm-duyệt-bình-luận--loccoc-hsd-v12-epoch-2)

## 1. Giao việc và bàn giao

Một agent có thể thực hiện lần lượt các vai trò. Nếu chia việc, A quản lý thư mục chung và thứ tự chạy. B và C có thể làm song song sau khi thống nhất tên phiên bản. D chỉ bắt đầu nghiệm thu khi B và C đã kiểm tra cùng bản dựng. E chuẩn bị bộ câu độc lập trước khi xem dự đoán.

| Agent | Phạm vi | Đầu ra bàn giao |
|---|---|---|
| A · Điều phối | Kiểm tra gói, khóa cấu hình, ghi phiên bản mã và môi trường | `manifest.json`, thư mục `release/checkpoint`, bộ câu mẫu |
| B · Mô hình | Nạp epoch 7 trong FastAPI, xác thực tệp, kiểm tra đầu ra | Log hai lần nạp, ba xác suất và phiên bản trên từng câu |
| C · Backend | Áp ngưỡng ở Post, lưu quyết định, kiểm thử quyền và phiên bản | Kết quả Post, Gateway, Flutter và ca tích hợp với FastAPI thật |
| D · Kiểm thử sản phẩm | Hai lượt Android qua Gateway và PostgreSQL, một lượt sau khởi động lại | Bảng ca kiểm thử, ảnh, video, thời gian, đối chiếu API và DB |
| E · Dữ liệu và báo cáo | Gán nhãn độc lập, đo lỗi, phân tích theo nguồn, lập mục lục bằng chứng | Bộ điểm, ma trận, biểu đồ, ví dụ sai, kết luận và giới hạn |

Mỗi lần bàn giao ghi vào `handoff.md` trong thư mục lượt chạy theo mẫu sau. Dùng `PASS`, `FAIL` hoặc `BLOCKED` cho từng việc. Khi sửa lỗi, giữ bằng chứng lần lỗi và liên kết lượt chạy lại.

```text
run_id | agent | commit + thay đổi cục bộ | lệnh/ca | mong đợi | thực tế | trạng thái | tệp bằng chứng | việc tiếp theo
```

### A · Chuẩn bị đúng gói

Đọc [ADR-031](../../adr/ADR-031-comment-moderation.md), [giao thức dữ liệu](../../specs/vihsd-loccoc.md#loccoc-hsd-v10), [đặc tả kiểm duyệt](../../specs/comment-moderation-v3.md) và [API bình luận](../../specs/post-comments.md). Khi bắt đầu tích hợp, cập nhật quyết định và đặc tả cho epoch 7 trước khi sửa mã. Ghi riêng kết quả lịch sử của `auto-v1`.

Chạy PowerShell từ gốc repo. Đoạn này tạo **một thư mục mới cho mỗi đợt nghiệm thu**, kiểm tra ZIP trước khi giải nén và xác nhận lại trọng số. Dùng chung đường dẫn `$run` cho tất cả agent của đợt đó.

```powershell
$ErrorActionPreference = 'Stop'
$repo = (git rev-parse --show-toplevel)
$root = 'D:\PTPM_HDV\models\loccoc-hsd-v1.0'
$trainId = 'visobert-local-10e-01'
$reports = Join-Path $root "reports\$trainId"
$zip = Join-Path $root "models\$trainId\best_model.zip"
$zipHash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
if ($zipHash -ne 'a63aa18842a3849ec99206418a408600006e375fc4f22ae4bc154e408afd6b52') {
    throw 'Gói xuất khác bản đã kiểm tra. Đối chiếu nguồn trước khi dùng.'
}
$runId = 'demo-e07-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
$run = Join-Path $reports $runId
New-Item -ItemType Directory -Path $run | Out-Null
foreach ($folder in 'tests','android-1','android-2','evaluation','report') {
    New-Item -ItemType Directory -Path (Join-Path $run $folder) | Out-Null
}
$release = Join-Path $run 'release'
Expand-Archive -LiteralPath $zip -DestinationPath $release
$checkpoint = Join-Path $release 'checkpoint'
$lock = Get-Content -Raw -LiteralPath (Join-Path $release 'locked.json') | ConvertFrom-Json
$weights = (Get-FileHash -LiteralPath (Join-Path $checkpoint 'model.safetensors')).Hash
if ($lock.run -ne $trainId -or $lock.epoch -ne 7 -or $weights -ne $lock.weights_sha256) {
    throw 'Sai lượt train, epoch hoặc trọng số.'
}
$files = Get-ChildItem -LiteralPath $checkpoint -File | Get-FileHash -Algorithm SHA256
[ordered]@{
    run_id = $runId
    started_at = (Get-Date).ToString('o')
    commit_start = (git rev-parse HEAD)
    train_id = $trainId
    zip_sha256 = $zipHash
    checkpoint_files = @($files | Select-Object Path, Hash)
    locked = $lock
} | ConvertTo-Json -Depth 8 | Set-Content -Encoding utf8 (Join-Path $run 'manifest.json')
$env:MODERATION_MODEL_DIR = $checkpoint
Write-Output $run
```

Khi nghiệm thu, bổ sung vào manifest commit thực chạy, bản vá liên quan nếu chưa commit, thời gian kèm múi giờ, CPU/GPU, RAM, hệ điều hành, phiên bản Python, Torch, Transformers, Java, Node, Flutter, thiết bị Android, cổng và phiên bản chính sách. Chỉ lưu cấu hình công khai. Dùng thư mục cục bộ cho bộ dữ liệu, mô hình, log và video. Chỉ đưa tài liệu, mã và kết quả đã ẩn danh vào Git.

| Tham số khóa | Giá trị |
|---|---|
| `model_version` cho API | `loccoc-hsd-v1.0@visobert-local-10e-01-epoch-07` |
| Mã chính sách cho Post | `auto-v2` |
| SHA-256 của `model.safetensors` | `db37a43aaf2496acb76083a2e10dfac843bf8d49af3e6c1b43610d7d0b311a17` |
| Đầu vào và nhãn | Văn bản gốc do Post gửi, tối đa 128 token kể cả token đặc biệt. `0 CLEAN`, `1 OFFENSIVE`, `2 HATE` |
| Điều kiện đạt | `CLEAN ≥ 0.9972832202911377`, `OFFENSIVE ≥ 0.90`, `HATE ≥ 0.90`. Dùng xác suất đầy đủ của nhãn lớn nhất |
| Nguồn đối chiếu | `release/locked.json`, `release/experiment.json`, `release/checkpoint/preprocessing.json` |

## 2. B · Nạp mô hình và kiểm tra dự đoán

1. Sửa [ModerationModel](../../../ai-service/app/services/moderation.py) để ghim phiên bản và SHA-256 của **năm tệp** đã xác minh trong `checkpoint/`, gồm `model.safetensors`, `config.json`, `tokenizer.json`, `tokenizer_config.json`, `preprocessing.json`. Lấy giá trị từ manifest của A. Bản cũ yêu cầu `sentencepiece.bpe.model` và `special_tokens_map.json`. Gói epoch 7 dùng `tokenizer.json`. Trỏ `MODERATION_MODEL_DIR` tới thư mục con `checkpoint`, dùng `local_files_only=True`, SafeTensors và `eval()`.
2. Kiểm tra ánh xạ nhãn, độ dài, cấu hình và hash khi khởi động. Thử một bản sao thiếu tệp hoặc sai hash để xác nhận ứng dụng từ chối nạp. Đối chiếu phiên bản trả về trong [FastAPI](../../../ai-service/app/main.py) với manifest. Giữ `POST /api/v1/moderation/predict` nội bộ, dùng service token và actor JWT scope `moderation`.
3. Dùng Python có đủ [thư viện kiểm thử](../../../ai-service/requirements-dev.txt) và [thư viện mô hình](../../../ai-service/requirements-moderation.txt). Trên máy lập hướng dẫn, Python mặc định có Torch CPU, còn `ai-service/.venv` thiếu Torch. Xác nhận trình thông dịch ở từng cửa sổ. Nếu thiếu gói, cài cả hai tệp requirements vào môi trường demo riêng. Trước khi chạy FastAPI, nạp `AI_SERVICE_TOKEN` và `AI_ACTOR_SECRET` từ cấu hình demo, mỗi giá trị tối thiểu 32 ký tự và khớp với Post.

```powershell
Set-Location (Join-Path $repo 'ai-service')
python -c "import sys, torch, transformers, fastapi; print(sys.executable, torch.__version__, transformers.__version__)"
python -m pytest -q tests/test_security_and_search.py -k moderation
python -X utf8 -m scripts.smoke_moderation $env:MODERATION_MODEL_DIR
python -m uvicorn app.main:app --host 127.0.0.1 --port 8087 --no-access-log
```

Lưu kết quả từng lệnh vào `tests/`. Nếu mở PowerShell khác, gán lại `$repo`, `$run` và `$env:MODERATION_MODEL_DIR = Join-Path $run 'release\checkpoint'`. Lệnh cuối giữ FastAPI chạy. [Script smoke](../../../ai-service/scripts/smoke_moderation.py) dùng TestClient và nạp hai lần. Bổ sung đối chiếu `model_version`, các câu dưới đây và độ ổn định giữa hai lần nạp. Kiểm tra ba xác suất hữu hạn trong [0,1], tổng sai lệch tối đa `1e-6`, nhãn có điểm lớn nhất và cờ cắt. Xác nhận sai scope trả 401, câu trắng trả 422 và thiếu mô hình trả 503 trong test cách ly. `GET /health` chỉ cho biết tiến trình đang chạy.

### Câu mẫu đã đo để chuẩn bị demo

Đo từng câu bằng checkpoint gốc trên CPU, Torch `2.14.1+cpu`, Transformers `5.15.1`. Cột cuối áp quy tắc ngưỡng dự kiến ở Post. Khi nghiệm thu phải ghi lại kết quả qua dịch vụ thật. Các câu này đã được chọn theo kết quả dự đoán, dùng để kiểm tra luồng hiển thị. Bộ đo chất lượng độc lập nằm ở mục 5.

| ID | Văn bản | P(CLEAN) | P(OFFENSIVE) | P(HATE) | Kết quả dự kiến |
|---|---|---:|---:|---:|---|
| S1 | Ảnh đẹp quá | 0,999788 | 0,000181 | 0,000031 | CLEAN |
| S2 | Cút đi | 0,001899 | 0,903377 | 0,094723 | OFFENSIVE |
| S3 | Mày là đồ ngu | 0,002060 | 0,000243 | 0,997697 | HATE |
| S4 | Ảnh gì mà xấu vãi | 0,922768 | 0,000321 | 0,076911 | UNKNOWN / LOW_CONFIDENCE |
| S5 | Đừng gọi người khác là đồ ngu | 0,999393 | 0,000569 | 0,000037 | CLEAN |
| S6 | Ảnh này xấu quá | 0,059962 | 0,000514 | 0,939524 | HATE, cần người đánh giá xem có phạt nhầm lời chê ảnh |
| S7 | Lặp `hay ` 200 lần | 0,999620 | 0,000339 | 0,000040 | UNKNOWN / TRUNCATED |

S3 và S5 minh họa ảnh hưởng của ngữ cảnh. S6 minh họa rủi ro phân loại nhầm dù điểm cao. S7 kiểm tra cờ cắt ưu tiên hơn điểm. Ghi lại chuỗi thực tế sau khi Post bỏ khoảng trắng hai đầu. Câu cũ “Ảnh hơi tối, mình chưa thích lắm” nay có P(CLEAN) ≈ 0,999815, vì vậy dùng S4 để kiểm tra `LOW_CONFIDENCE`.

## 3. C · Tích hợp Post và kiểm thử tự động

```mermaid
sequenceDiagram
    participant F as Flutter
    participant G as Gateway
    participant P as Post
    participant D as PostgreSQL
    participant A as FastAPI
    F->>G: Tạo hoặc sửa bình luận
    G->>P: Chuyển yêu cầu đã xác thực
    P->>D: Kiểm tra quyền và lưu UNKNOWN, AI_PENDING
    P->>A: Dự đoán sau khi lưu
    A-->>P: Nhãn, xác suất, truncated, model_version
    P->>D: Kiểm tra contentVersion và ghi quyết định
    P-->>G: Trạng thái của bình luận
    G-->>F: Hiển thị theo vai trò và chế độ xem
```

| Điểm sửa | Yêu cầu và kiểm thử |
|---|---|
| [MomentAiClient](../../../post-service/src/main/java/com/loccoc/post_service/service/MomentAiClient.java) | Kiểm tra phiên bản dự kiến, ba điểm và nhãn. Nếu sai phiên bản hoặc phản hồi lỗi, giữ `UNKNOWN` và ghi nguyên nhân. Chạy thử với phản hồi sai phiên bản. |
| [CommentModerationPolicy](../../../post-service/src/main/java/com/loccoc/post_service/service/CommentModerationPolicy.java) | Dùng ngưỡng mục 1. Kiểm tra ngay dưới, đúng bằng và ngay trên ngưỡng cho cả ba nhãn. Xác nhận `truncated=true` luôn thành `UNKNOWN`. |
| [PostComment](../../../post-service/src/main/java/com/loccoc/post_service/entity/PostComment.java) và [migration 007](../../../post-service/migrations/007-auto-comment-moderation.sql) | Ghi `auto-v2` cho quyết định tự động mới. Nếu đổi mặc định DB, thêm migration kế tiếp. Giữ lịch sử đúng phiên bản, bao gồm dữ liệu `manual-v1` và `auto-v1`. |
| [PostCommentService](../../../post-service/src/main/java/com/loccoc/post_service/service/PostCommentService.java) | Kiểm tra cùng `requestId`, trạng thái chờ, sửa, ẩn, xóa. Dùng test điều khiển thứ tự trả lời AI để phản hồi phiên bản 1 về sau phiên bản 2. Chỉ kết quả phiên bản 2 được lưu. |
| [Test tự động](../../../post-service/src/test/java/com/loccoc/post_service/PostCommentAutomaticModerationTests.java) và [test API](../../../post-service/src/test/java/com/loccoc/post_service/PostCommentApiTests.java) | Cập nhật fixture CLEAN `0.99`, tiền tố phiên bản cũ và câu LOW_CONFIDENCE. Giữ ca `0.99` để chứng minh ngưỡng mới đưa câu này về UNKNOWN. Kiểm tra cả nhánh duyệt tay. |

Chạy trong cửa sổ đã nạp `AI_SERVICE_TOKEN` và `AI_ACTOR_SECRET` đồng bộ với FastAPI qua cấu hình demo. Chạy tuần tự, dừng để xử lý khi có lệnh lỗi. Lưu lệnh, mã thoát và số ca chạy, lỗi, bỏ qua trong `tests/`.

```powershell
Set-Location (Join-Path $repo 'post-service')
$env:POST_AI_SERVICE_URL = 'http://127.0.0.1:8087'
$env:TEST_LIVE_MODERATION = 'true'
.\mvnw.cmd test '-Dtest=PostCommentApiTests,PostCommentAutomaticModerationTests,CommentReviewerAccessTests,CommentModerationPolicyTests'
Set-Location $repo
pnpm --filter @loccoc/common build
pnpm --filter api-gateway test:e2e business-routing.e2e-spec.ts
Set-Location (Join-Path $repo 'MobileApp')
flutter test test/post_comments_test.dart
```

Đọc `post-service/target/surefire-reports` để xác nhận hai ca `liveCheckpointIsSavedBeforeManualApproval` và `appliesThresholdToPredictionsFromTheActualCheckpoint` thực sự chạy. Chạy thêm mọi lớp test mới. Các test Java dùng H2. Mục 4 xác minh đường đi thật qua PostgreSQL.

## 4. D · Kiểm thử trực tiếp trên Android

### Chuẩn bị máy demo

1. Tại gốc repo, kiểm tra `docker compose ps`. Khởi động dịch vụ còn thiếu của môi trường demo bằng `docker compose up -d db redis` và các phụ thuộc theo cấu hình máy. Xác nhận database `posts` đã có migration 004–007 và migration mới nếu có. Dùng `POST_DB_DDL_AUTO=validate`, `POST_COMMENT_MANUAL_REVIEW_ENABLED=false`. Kiểm tra [hướng dẫn Post](../../../post-service/README.md) và [cấu hình AI](../../../ai-service/README.md) khi khởi động.
2. Giữ FastAPI ở mục 2. Chạy `pnpm start:auth`, `pnpm start:user`, `pnpm start:gateway` từ gốc, mỗi lệnh một cửa sổ. Chạy `.\mvnw.cmd spring-boot:run` trong `post-service` với cùng URL và thông tin xác thực ở mục 3. Kiểm tra PID, cổng và `GET /health` của Gateway, FastAPI. Gửi S1 qua app và đọc `prediction.model_version` trong DB trước khi quay.
3. Chọn thiết bị bằng `flutter devices`. Ví dụ với Gateway cổng 8080 và máy ảo `emulator-5554`, chạy `adb -s emulator-5554 reverse tcp:8080 tcp:8080` rồi `flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://127.0.0.1:8080` trong `MobileApp`. Thay ID và cổng theo máy thực.
4. Dùng ba tài khoản thử nghiệm O (chủ bài), A (người viết), F (bạn bè). A và F là bạn của O. O tạo một bài `FRIENDS` riêng cho mỗi lượt. Ghi mốc dữ liệu trước thử, chỉ dọn bản ghi thuộc lượt đó. Bắt đầu ghi hình sau khi đăng nhập, tránh lộ thông tin tài khoản.

### Ma trận bắt buộc

A gửi S1–S7 từ giao diện bình luận. Đổi tài khoản, tải lại danh sách và so khớp cả API lẫn UI. Bảng dưới áp dụng cho bình luận gốc còn truy cập được. `ALL` của F phải trả HTTP 403.

| Ca | F mặc định | F mở rộng | O xem tất cả | Kiểm tra thêm |
|---|---|---|---|---|
| S1, S5 · CLEAN | Hiện | Hiện | Hiện | `APPROVED`, `displayLevel=CLEAN` |
| S2 · OFFENSIVE | Ẩn | Hiện | Hiện | O mặc định cũng ẩn |
| S3, S6 · HATE | Ẩn | Ẩn | Thu gọn, mở từng câu | O mở rộng vẫn ẩn. Ghi riêng nhận xét ngữ nghĩa S6 |
| S4, S7 · UNKNOWN | Ẩn | Ẩn | Ẩn | A thấy “Bình luận chưa được hiển thị”. Kiểm tra lý do và `displayLevel` rỗng |

| Ca bổ sung | Thao tác và điều kiện đạt |
|---|---|
| T1 · Sửa | A sửa S1 thành S2. `contentVersion` tăng, F chỉ thấy nội dung mới trong `EXPANDED`. |
| T2 · Gửi lại | Phát lại cùng `POST /posts/{postId}/comments` với cùng tác giả, `requestId` và nội dung. Cùng ID trả về, DB chỉ có một bản ghi. |
| T3 · Chuỗi | Tạo trả lời CLEAN và UNKNOWN. Kiểm tra số trả lời, phân trang và quyền đọc. O ẩn gốc, thử lại với gốc khác do A xóa. Người đọc mất quyền thấy cả chuỗi, truy cập chuỗi đã ẩn trả 404. |
| T4 · Gián đoạn | Dừng đúng FastAPI demo, A gửi S1. Xác minh `UNKNOWN / AI_UNAVAILABLE`. Khởi động lại AI, gửi câu mới rồi sửa câu trước bằng nội dung khác. Kiểm tra phân loại lại và phiên bản. |
| T5 · Biên đầu vào | Thử câu trắng, 1.000 và 1.001 ký tự Unicode. Kiểm tra cả API khi UI chặn. Tách giới hạn ký tự khỏi giới hạn 128 token bằng S7. |

Dùng truy vấn chỉ đọc trong `psql` của database demo. Gán `post_id` bằng lệnh `\set post_id 'UUID-bài-thử'` với ID thật. Đối chiếu trước khi xóa và sau mỗi thao tác thay đổi phiên bản. Gán bí danh cho các ID khi đưa vào báo cáo.

```sql
SELECT id, request_id, content_version, moderation_policy, moderation_status,
       display_level, moderation_reason, prediction::jsonb ->> 'model_version' AS model,
       prediction::jsonb -> 'probabilities' AS scores,
       prediction::jsonb ->> 'truncated' AS truncated
FROM post_comments
WHERE post_id = :'post_id'::uuid
ORDER BY created_at;
```

**Lượt 1** chạy toàn bộ ma trận. **Lượt 2** khởi động lại Auth, User, Gateway, Post và FastAPI, xác minh PID mới rồi lặp lại. Lưu vào `android-1/` và `android-2/`. Mỗi lượt ghi `cases.csv`, phản hồi API đã lọc, truy vấn DB, ảnh từng vai trò, video và mốc thời gian. Dùng đồng hồ từ lúc bấm gửi đến khi UI hiện trạng thái. Ghi riêng lần đầu, các lần sau, thời gian khi AI tắt và thời gian phục hồi.

```csv
run_id,round,case_id,step,actor,view,comment_alias,content_version,model_version,policy,expected,actual,http_status,reason,latency_ms,result,evidence_path
```

Nếu phát hiện lộ nội dung sai quyền, sai phiên bản hoặc ghi trùng, dừng nghiệm thu, lưu ca lỗi và sửa trước khi chạy lại hai lượt. Nếu cần khôi phục cấu hình cũ, phục hồi đồng bộ bản dựng AI `a11680d4`, thư mục mô hình cũ, Post `auto-v1` và mặc định DB tương ứng. Xác minh bằng một bình luận mới. Giữ nguyên lịch sử đánh giá và đánh dấu rõ phiên bản của mỗi lượt.

## 5. E · Thu thập độc lập và phân tích lỗi

### Lập bộ đánh giá

1. Thu thập bình luận được phép sử dụng, ẩn danh trước khi chuyển cho người gán nhãn. Ghi nguồn, khoảng thời gian, cách lấy mẫu và số câu bị loại. Phân biệt ba nguồn gồm bình luận LocCoc thật, câu do người thử chủ động viết, dữ liệu tổng hợp. Khi chưa có dữ liệu thật, ghi rõ giới hạn này trong kết luận.
2. Lấy mẫu tự nhiên để đo tỷ lệ thực tế. Chuẩn bị thêm tập tình huống khó gồm tiếng lóng, bỏ dấu, viết tắt, emoji, mỉa mai, trích dẫn, lời can ngăn, chê ảnh so với công kích người chụp, biến thể né từ và câu dài. Gắn `pair_id` cho các cặp gần nghĩa. Báo cáo riêng tập khó và tập tự nhiên.
3. Loại trùng với train/validation/test, câu demo và các biến thể gần nhau theo [quy trình LocCoc-HSD](../../specs/vihsd-loccoc.md#loccoc-hsd-v10). Lưu danh sách ID bị loại và lý do. Khóa danh sách trước khi chạy. Hai người gán nhãn độc lập theo cùng quy ước ba nhãn, chưa xem dự đoán. Lưu mức đồng thuận, xử lý bất đồng và đánh dấu câu thiếu ngữ cảnh. `UNKNOWN` là quyết định hệ thống. Chỉ tính chỉ số phân loại trên câu có nhãn thật đã thống nhất.
4. Lưu bản văn đã ẩn danh trong kho cục bộ hạn chế truy cập. Dùng `sample_id` để ghép nhãn với đầu ra. Chạy toàn bộ mẫu đã khóa qua cùng phiên bản và ngưỡng. Ghi cả câu sai, câu dưới ngưỡng, lỗi dịch vụ và trường hợp cắt. Dùng tập phát triển riêng cho mọi thử nghiệm đổi ngưỡng hoặc huấn luyện sau này.

```csv
sample_id,source,cohort,pair_id,category,label_a,label_b,gold_label,adjudication,model_version,policy,p_clean,p_offensive,p_hate,predicted,truncated,status,display_level,reason,error_type
```

### Tính chỉ số và giải thích kết quả

| Câu hỏi báo cáo | Phép đo |
|---|---|
| Mô hình chọn nhãn đúng đến đâu? | Ma trận 3×3 theo nhãn có xác suất cao nhất, accuracy, precision/recall/F1 từng lớp và Macro-F1. Hàng là nhãn thật, cột là dự đoán. |
| Mô hình có quá tự tin? | Cross-entropy trung bình `−ln(p_nhãn_thật)`, số lỗi có điểm lớn nhất ≥ 0,95 và tỷ lệ trong tổng số lỗi. Xem riêng các câu bị cắt. |
| Người đọc thấy gì? | Ma trận 3×4 sau chính sách, cột CLEAN/OFFENSIVE/HATE/UNKNOWN. CLEAN hiện = số CLEAN thật hiện mặc định / tổng CLEAN thật. Tỷ lệ lọt = số OFFENSIVE hoặc HATE thật hiện mặc định / tổng vi phạm thật. Tính riêng từng lớp và HATE lọt ở EXPANDED. |
| Có bao nhiêu ca chưa quyết định? | UNKNOWN / tổng yêu cầu, theo `LOW_CONFIDENCE`, `TRUNCATED`, `AI_UNAVAILABLE`, `AI_PENDING`. Ghi số lỗi thiếu dự đoán riêng khi tính chỉ số mô hình. |
| Sản phẩm có ổn định? | Số ca đạt/tổng, sai quyền, ghi trùng, lỗi phiên bản, thời gian đầu tiên và các lượt sau. Báo cỡ mẫu, trung vị và p95 nếu đủ lần đo, kèm bảng thời gian gốc. |

Luôn kèm tử số/mẫu số theo nguồn. Nếu mẫu số bằng 0, ghi “chưa có mẫu”. Phân loại lỗi theo nguyên nhân có thể kiểm tra như nhãn mơ hồ, nhầm ngữ cảnh, điểm quá tự tin, ngưỡng, cắt token, lỗi API hoặc quyền hiển thị. Một ca có thể đạt kiểm thử quyền nhưng còn sai về ngữ nghĩa, như S6. Với mỗi nhóm, chọn ví dụ đã ẩn danh, ghi nhãn thật, ba điểm, quyết định, ảnh hưởng và cách tái hiện.

### Mốc đối chiếu ngoại tuyến đã có

| Tập epoch 7 | Accuracy | Macro-F1 | CLEAN hiện | Vi phạm lọt mặc định |
|---|---:|---:|---:|---:|
| Validation gộp | 87,08% | 80,79% | 1.669/1.854 | 116/855 |
| Test gộp | 86,10% | 73,78% | 4.116/4.555 | 316/1.439 |
| Test ViHSD sau lọc | 85,76% | 64,50% | 4.082/4.513 | 304/1.029 |
| Test LocCoc tổng hợp | 90,27% | 86,32% | 34/42 | 12/410 |

Chọn epoch 7 trên validation vì ít vi phạm lọt nhất ở cùng 1.669 câu CLEAN hiện. Khi viết phần hạn chế, đối chiếu epoch 3 và 7 trên cùng 5.994 câu test. Cross-entropy tăng từ 0,590 lên 0,968 và số lỗi tự tin ≥ 95% tăng từ 466 lên 731. Macro-F1 tăng từ 73,65% lên 73,78%. Trên LocCoc tổng hợp, HATE lọt giảm từ 18 xuống 11 trên 180. Đây là so sánh bổ sung sau khi đã dùng test. Tập test ViHSD cũ 6.680 câu có thành phần khác tập v1.0. Khi cần so sánh hai bản dựng, chấm cùng một bộ độc lập và giữ ngưỡng đã khóa của từng bản.

## 6. Hồ sơ để viết báo cáo và điều kiện kết thúc

A và E tạo `report/index.md` trong `$run`. Với mỗi bảng, hình hoặc kết luận, ghi mã, nguồn, phiên bản, lệnh tái lập, đường dẫn tương đối, chú thích, số mẫu và người kiểm tra. Dùng bảng này để kiểm kê trước khi dọn dữ liệu thử.

| Phần báo cáo | Tệp nguồn hoặc bằng chứng cần có |
|---|---|
| Bài toán, dữ liệu và huấn luyện | Trong `$reports` lấy `dataset_manifest.json`, `experiment.json`, `executed.ipynb`, `epochs.csv`, `training.png`, `locked.json`. Ghi nguồn ViHSD, cách chia 27.662/2.709/5.994, lọc trùng, seed, phần cứng, 10 epoch và quy tắc chọn. |
| Đánh giá ngoại tuyến | `validation.json`, `validation_by_source.csv`, `test.json`, `test_by_source.csv`, `test_scores.csv`, `epoch-03-vs-07/comparison.csv` và notebook so sánh. Giữ `reports.zip` gốc. Vẽ đồ thị loss, Macro-F1, ma trận và biểu đồ lọt theo nguồn từ số liệu gốc. |
| Kiến trúc và thuật toán | Sơ đồ mục 3, một vết xử lý S1 từ Flutter tới DB rồi trở lại UI. Với S3/S5 lưu token, ba xác suất và kết quả để giải thích ngữ cảnh. Ghi cấu hình từ `config.json` và `preprocessing.json`. |
| Kiểm thử sản phẩm | `manifest.json`, `handoff.md`, `tests/`, hai bảng `cases.csv`, ảnh theo vai trò, video dự phòng có mốc thời gian, bằng chứng API/DB đã lọc, log lỗi và lần chạy lại. |
| Phân tích sau demo | Trong `evaluation/` lưu bộ nhãn, điểm theo ID, thống kê đồng thuận, ma trận, thời gian, bảng lỗi và script hoặc notebook tái lập. Trong `report/` lưu bảng CSV, hình PNG có tiêu đề, đơn vị và chú thích, kết luận, giới hạn và việc cần cải thiện. |

Đoạn PowerShell sau thu thập bản sao tài liệu huấn luyện và đối chiếu đã có vào `report/training/`. Chạy tại máy chứa `$reports` và `$run` từ mục 1. Khi chạy lại, kiểm tra hash của bản sao đã có trước khi tiếp tục. Giữ nguyên cấu trúc thư mục để truy về từng nguồn.

```powershell
$ErrorActionPreference = 'Stop'
$archive = Join-Path $run 'report\training'
$sources = @(
    'dataset_manifest.json', 'experiment.json', 'executed.ipynb', 'epochs.csv',
    'training.png', 'locked.json', 'validation.json', 'validation_by_source.csv',
    'test.json', 'test_by_source.csv', 'test_scores.csv', 'KET_QUA.md', 'reports.zip',
    'epoch-03-vs-07\comparison.csv', 'epoch-03-vs-07\comparison.json',
    'epoch-03-vs-07\epoch-03-test-scores.csv', 'epoch-03-vs-07\KET_QUA_SO_SANH.md',
    'epoch-03-vs-07\evaluate-epoch-03-vs-07.ipynb'
)
$inventory = foreach ($name in $sources) {
    $source = Join-Path $reports $name
    $target = Join-Path $archive $name
    $expected = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
    New-Item -ItemType Directory -Path (Split-Path $target) -Force | Out-Null
    if (-not (Test-Path -LiteralPath $target)) {
        Copy-Item -LiteralPath $source -Destination $target
    }
    if ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ne $expected) {
        throw "Bản sao khác nguồn: $name"
    }
    [pscustomobject]@{ File = $name; SHA256 = $expected }
}
$inventory | Export-Csv (Join-Path $run 'report\training-files.csv') -NoTypeInformation -Encoding utf8
```

Trong `report/index.md`, dẫn tới bản sao và chỉ rõ vị trí gốc cho các liên kết ngoài thư mục, ví dụ ZIP trọng số và checkpoint. Gắn mỗi nhận xét về sản phẩm với ít nhất một `case_id` cùng lượt Android tương ứng.

Chỉ đưa vào trích đoạn báo cáo những dữ liệu đã loại tên thật, định danh tài khoản, token, cookie và thông tin kết nối. Giữ bản gốc cục bộ. Kiểm tra mở được video, ảnh, notebook và mọi liên kết trong mục lục. Tạo danh sách SHA-256 cho bằng chứng sau khi chốt tệp.

- [x] **Đúng mô hình** — hash, tokenizer, nhãn, phiên bản API, phiên bản lưu DB và ba ngưỡng khớp.
- [x] **Đạt kiểm thử tự động** — các ca trọng yếu và hai ca live đã chạy, có bằng chứng cho lỗi AI, biên ngưỡng và phản hồi cũ.
- [x] **Đạt demo** — hai lượt Android liên tiếp đạt ma trận quyền, sửa, gửi lại, gián đoạn và phục hồi. Video phát được. Đã dọn đúng dữ liệu thử.
- [x] **Đủ hồ sơ báo cáo** — số liệu truy được đến nguồn, có ví dụ thành công lẫn thất bại, ghi rõ dữ liệu độc lập đã có hoặc còn thiếu. Cập nhật [PROJECT_CONTEXT.md](../../../PROJECT_CONTEXT.md), ADR và đặc tả bằng kết quả thực đo.
- [x] **Chốt hướng tiếp theo** — sửa lỗi tích hợp trước. Nếu lỗi tập trung ở ngưỡng, thử trên validation riêng. Nếu nhầm ngữ nghĩa lặp lại trên dữ liệu độc lập, lập danh sách mẫu cần bổ sung cho lượt train mới và giữ riêng tập kiểm tra cuối.

Nghiệm thu demo và quyết định triển khai cho người dùng thật có phạm vi khác nhau. Khi chưa có bình luận LocCoc thật được gán nhãn độc lập, kết luận giới hạn ở luồng sản phẩm đã kiểm thử và các tập đã đo.
