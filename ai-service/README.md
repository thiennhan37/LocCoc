# LocCoc AI service

The single Python AI runtime for image enhancement and semantic search.
The retired Nest enhancement implementation is now `app/enhancement`; its original
fixed prompts were written by NhanTr and are preserved.
Gemini Embedding 2 produces one vector per JPEG or text query (768 dimensions by
default). Visual search first translates the user's query into English with
`gemini-3.1-flash-lite`; Post retains the original text for fuzzy caption matching.
The vector space/profile is `gemini2-d768-imgv1-queryv1`; the collection is
`moments_gemini2_d768_v1`. No GPU, torch, transformers, model downloads, URL fetch,
public embeddings endpoint or legacy embedding provider remains in the runtime.

## Local setup (PowerShell)

```powershell
cd ai-service
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
# Preserve existing .env; copy .env.example only when the file does not exist.
.\.venv\Scripts\python.exe -m pytest -q
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8087 --no-access-log
```

`GEMINI_EMBEDDING_API_KEY` belongs only in ignored `ai-service/.env` or a secret manager.
The existing key field is preserved by consolidation. Enabling semantic runtime
also requires distinct `AI_SERVICE_TOKEN` and `AI_ACTOR_SECRET` (>=32 characters),
Qdrant/Redis, and nonzero provider request caps. Zero caps fail closed. Configure
caps against your actual provider/project quota; application caps do not change
Google quota and are request-count limits, not authoritative billing estimates.

All operations require the service token and a signed, <=60-second actor JWT
with issuer `post-service`, audience `loccoc-ai`, owner UUID and exact operation.
Only process liveness (`GET /health/live`) is anonymous. Docs/CORS are disabled.
Readiness validates the index and Redis and requires a successful provider call
within five minutes. `POST /internal/canary`, scoped `health`, explicitly performs
a quota-reserved live text probe; ordinary health checks never call Gemini.
Use liveness, rather than semantic readiness, for container restart policy.

Internal contracts:

- `POST /internal/search`: strict query/limit/filters; returns IDs/versions only.
- `PUT /internal/assets/{assetId}/{version}`: processed JPEG <=2 MiB, <=1536 axes;
  base64url JSON `x-ai-metadata` contains capturedAt/albumId/place. Owner comes
  from the capability; point UUID includes owner + asset + version + profile.
- `DELETE /internal/assets/{assetId}`: mandatory owner/asset filter.

Retries are disabled for interactive provider requests. Timeout/429/config errors
are sanitized; Redis reservations bound requests across instances and fail closed.
Query cache is bounded (512 vectors/15 minutes), HMAC keyed by owner/profile/exact
formatted query. Neither vectors nor cache hits bypass MomentService's final ACL.

`QUERY_TRANSLATION_ENABLED=true` enables English normalization; the configurable
model is `GEMINI_QUERY_TRANSLATION_MODEL`. Translation uses the explicit
`GEMINI_EMBEDDING_API_KEY` client and requires that key to allow text generation
for the selected model; it never uses the enhancement or legacy key. Each cold
translation reserves one additional request against the existing query RPM and
daily/monthly caps; no caps are raised automatically. Owner/model/prompt-scoped
translations are cached for 15 minutes (512 entries). Completed queries are also
cached before translation and identical concurrent requests share both provider
calls. Translation timeout/invalid output/model errors fall back to embedding the
original query (30-second result cache). Quota/Redis budget failures stay closed;
embedding/index failures use Post's metadata-only fallback unless
`requireSemantic=true`. A translation outage alone no longer disables image search.
The internal search deadline is 9 seconds; per-call application timeouts remain
bounded by `PROVIDER_TIMEOUT_SECONDS`. Generation sends the provider-required
10-second HTTP deadline while the shorter local application timeout still applies.
Set `QUERY_TRANSLATION_ENABLED=false` to roll back only query normalization;
image vectors/collections do not need reindexing. See
[query routing and fuzzy text](../docs/specs/moments/english-query-fuzzy-caption.md).

## Explicit live smoke

```powershell
.\.venv\Scripts\python.exe scripts/smoke_gemini.py --live
```

Exactly two requests: a synthetic red-square JPEG and a Vietnamese query. This
script does not access user photos and never prints a key or vector. It verifies
transport/vector shape only, not retrieval quality or latency targets. Exit codes:
0 pass, 1 provider failure, 2 missing key or missing explicit --live opt-in.
The initial smoke used the legacy paid key exactly twice, before the user clarified
it must not be used. After the user supplied and explicitly authorized the new
embedding-only key, a second two-call smoke passed. Authorized local activation
then passed an end-to-end image/query test with two further dedicated-key calls.
Total Gemini requests: legacy key 2, dedicated embedding key 4; no retry. Runtime never falls back
to legacy GEMINI_API_KEY or GOOGLE_API_KEY. No additional live calls are scheduled.

[Google embedding contract](https://ai.google.dev/gemini-api/docs/embeddings),
[official SDK](https://googleapis.github.io/python-genai/),
[service operations](../docs/specs/moments/operations.md).

## Image enhancement

`POST /ai/images/enhance` retains multipart `image` + `filterId` and binary response.
Choose one fixed filter ID.

| Filter ID | Effect |
| --- | --- |
| `handwritten_diary` | White diary overlay with short Vietnamese comments |
| `subject_sticker` | Transparent PNG with a white subject outline |
| `film_vintage` | Warm 35 mm print with fine film grain |
| `anime_illustration` | Hand-drawn linework and cel shading |
| `watercolor_painting` | Transparent washes on textured paper |
| `cinematic_night` | Deep blue nighttime lighting with warm highlights |

Python does not persist the generated image. Upload results through Java Post to publish them.

Configure in ignored `ai-service/.env` (not root `.env`):

```dotenv
IMAGE_ENHANCEMENT_ENABLED=true
GEMINI_API_KEY=<existing-image-provider-key>
GEMINI_IMAGE_MODEL=<your-image-model>
AI_SERVICE_TOKEN=<same-service-token-used-by-Gateway-and-Post>
# Set deliberate caps for your provider/project; zero prevents provider calls.
GEMINI_ENHANCEMENT_RPM=3
GEMINI_ENHANCEMENT_DAILY_CAP=20
GEMINI_ENHANCEMENT_MONTHLY_CAP=100
```

These example caps are local application limits. Embedding uses its separate
`GEMINI_EMBEDDING_API_KEY`, flags and budgets. Either feature can be disabled
independently. Enhancement needs Redis for atomic budget reservations, but does
not need Qdrant readiness. Do not silently reuse the embedding key for images.
The old Nest process read root `.env`; copy the existing image model/key into
Python's local configuration during deployment. This migration does not edit or
print existing secret files.

Gateway `api-gateway/.env` needs `AI_SERVICE_URL=http://127.0.0.1:8087` and matching
`AI_SERVICE_TOKEN`. Client calls use Gateway (:8080), never the internal token.
The current MVP is public at Gateway with IP throttling; account authorization
is not implemented for this endpoint. Direct Python image requests require the
service token. Semantic `/internal/*` additionally requires Post's signed actor
capability; the Gateway rejects `/ai/internal/*`.

[OpenAPI](openapi.yaml) imports into Bruno with Gateway as the default server:
use Multipart Form, file `image`, text `filterId`, and a client timeout over 60s.
The Gateway adds the trusted credential. `GET http://localhost:8087/health` and
`/health/live` are free process checks, not provider verification.

Input defaults to 10 MiB, output 20 MiB, single-frame decoded limit 40 MP;
`AI_MAX_INPUT_BYTES`, `AI_MAX_OUTPUT_BYTES` and `AI_MAX_IMAGE_PIXELS` can lower
these limits. MIME must match decoded format. Sticker output must actually
contain transparency. Deadline `AI_REQUEST_TIMEOUT_MS` (max/default 60,000)
covers upload, multipart parsing, queueing and processing. Disconnect cancels
provider work; quota is not refunded after a potentially billable attempt.
Provider storage/streaming and SDK retries/continuations are disabled. Multipart
may use temporary spooled files, closed after the request; no business record or
persistent image is written by enhancement.

From root, `npm run start:ai`, `npm run dev:ai` and `npm run test:ai` use the Python
service venv on Windows or Linux. The launcher reads `PORT` (or legacy
`AI_SERVICE_PORT`) from the process environment first, then `ai-service/.env`,
defaulting to 8087. The `moments` Compose profile builds the same Python image.
Java Post serves `/posts` and `/moments` on 8089.
[Unified deployment guide](../docs/specs/unified-ai.md)

### Kiểm duyệt bình luận · LocCoc-HSD v1.2, epoch 2

FastAPI phục vụ `loccoc-hsd-v1.2@visobert-v12-colab-10e-01-epoch-02`. Lấy `best_model.zip` của lượt `visobert-v12-colab-10e-01` từ thư mục lưu mô hình. Thư mục `checkpoint/` bên trong ZIP chứa năm tệp đã ghim SHA-256 trong [ModerationModel](app/services/moderation.py). Nạp `AI_SERVICE_TOKEN` và `AI_ACTOR_SECRET` từ cấu hình dùng chung với Post, mỗi giá trị ít nhất 32 ký tự. Chạy các lệnh dưới đây từ `ai-service` với môi trường Python của service.

```powershell
python -m pip install -r requirements-dev.txt -r requirements-moderation.txt
$loccocArchive = 'D:\PTPM_HDV\models\loccoc-hsd-v1.2\visobert-v12-colab-10e-01\best_model.zip'
python -m zipfile -e $loccocArchive models/loccoc-hsd-v1.2/epoch-02
$env:MODERATION_MODEL_DIR = (Resolve-Path models/loccoc-hsd-v1.2/epoch-02/checkpoint).Path
python -m pytest -q tests/test_security_and_search.py -k moderation
python -X utf8 -m scripts.smoke_moderation $env:MODERATION_MODEL_DIR
python -m uvicorn app.main:app --host 127.0.0.1 --port 8087 --no-access-log
```

`npm run start:ai` và `npm run dev:ai` chạy từ thư mục gốc, dùng `ai-service/.venv` và tự chọn `ai-service/models/loccoc-hsd-v1.2/epoch-02/checkpoint/` khi thư mục có sẵn và chưa đặt `MODERATION_MODEL_DIR` trong môi trường hoặc `ai-service/.env`. Git bỏ qua checkpoint. Lệnh `npm run test:ai` bỏ qua bước tự chọn. [Trình khởi động](../scripts/start-ai.mjs)

Endpoint nội bộ `POST /api/v1/moderation/predict` nhận JSON `{"text":"Ảnh đẹp quá"}`, service token và actor JWT có scope `moderation`. Mô hình đọc nguyên văn đầu vào với tokenizer cục bộ, trả ba xác suất, nhãn có xác suất lớn nhất, phiên bản và cờ `truncated` nếu vượt 128 token tính cả token đặc biệt. Post quyết định hiển thị theo `auto-v4` với ngưỡng `CLEAN 0.80`, `OFFENSIVE 0.72` và `HATE 0.78`. FastAPI trả HTTP 503 khi chưa nạp checkpoint và từ chối khởi động nếu thư mục đã cấu hình sai. [Chính sách hiển thị](../docs/specs/post-comments.md)

Khi khởi động với checkpoint, FastAPI chạy thử “Ảnh đẹp quá” và kiểm tra nhãn CLEAN cùng cờ không cắt trước khi nhận yêu cầu. Việc đọc trọng số lần đầu diễn ra bên ngoài thời hạn ba giây của Post. `/health` chỉ báo tiến trình đang chạy.

Script smoke dùng thông tin xác thực tạm, nạp mô hình hai lần và ghi JSON Lines cho S1–S7, gồm token của S3 và S5. Hai script `evaluate_moderation` và `evaluate_moderation_policy` đọc `MODERATION_MODEL_DIR` và đánh giá trên ViHSD gốc. Chạy chính sách v1.2 bằng `python -m scripts.evaluate_moderation_policy test --clean 0.80 --offensive 0.72 --hate 0.78`.
