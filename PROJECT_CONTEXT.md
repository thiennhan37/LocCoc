## Bài mới theo thời gian thực · 02/01/2027

Sau khi giao dịch thành công, Post gửi `post.created` qua Kafka. Chat kiểm tra phiên, quan hệ bạn bè và quyền xem bài trước khi gửi `feed:new`. Trang chủ dùng chung kết nối Socket.IO với Chat và giữ kiểm tra 30 giây để bù sự kiện bị lỡ. [Cấu hình và luồng cập nhật](docs/specs/ranked-feed.md#realtime-updates-2027-01-02)

## Cập nhật bảng tin Trang chủ · 02/01/2027

Flutter kiểm tra trang đầu khi ứng dụng trở lại màn hình, khi mở lại tab Trang chủ và mỗi 30 giây khi tab hiển thị. Nếu người dùng đang vuốt hoặc xem bài cũ, ứng dụng đợi đến khi họ trở lại đầu bảng tin. Khi danh sách thay đổi, ứng dụng dùng con trỏ đi kèm trang mới. [Đặc tả bảng tin](docs/specs/ranked-feed.md)

## Nâng cấp tài khoản từ Mobile

Hồ sơ Flutter mở danh mục Gold/VIP từ Payment, sử dụng phiên IAM và mở link PayOS trong trình duyệt. Khi quay lại app, Payment đối chiếu trạng thái đơn trước khi Flutter tải gói hiện tại. Payment xác minh phiên qua `GET /auth/me`. Để thanh toán thật cần cấu hình kênh PayOS và URL quay lại. [Hợp đồng Mobile](docs/specs/payment/payos-checkout-webhook.md#luồng-nâng-cấp-từ-hồ-sơ-trên-mobile)

## Hợp nhất Post và kiểm duyệt bình luận · 31/12/2026

PR #19 bổ sung bộ lọc chỉnh ảnh AI, chọn ảnh từ thư viện khi thiết bị thiếu camera và tải ảnh bài viết trong chat bằng phiên đăng nhập. Post dùng cổng `8089`, AI dùng `8087`. Cấu hình `POST_SERVICE_URL` của cả Gateway và Chat mặc định trỏ tới `http://127.0.0.1:8089`.

## Kiểm duyệt bình luận v3 · cập nhật 30/12/2026

**Kiểm duyệt bình luận dùng LocCoc-HSD v1.2 epoch 2 và `auto-v4`.** `npm run start:ai` tự chọn `ai-service/models/loccoc-hsd-v1.2/epoch-02/checkpoint` khi chưa cấu hình `MODERATION_MODEL_DIR`. Post áp dụng `CLEAN ≥ 0.80`, `OFFENSIVE ≥ 0.72`, `HATE ≥ 0.78`. OFFENSIVE và kết quả dưới ngưỡng với `P(HATE) < 0.10` cần xác nhận để đăng ở chế độ mở rộng. HATE và kết quả dưới ngưỡng còn lại được giữ lại. Tác giả có thể gửi yêu cầu xem xét theo đúng phiên bản nội dung. PostgreSQL của Post cần migration 008. [Đặc tả bình luận](docs/specs/post-comments.md)

**Đánh giá ngưỡng v1.2.** Trên tập test 5.979 câu đã dùng để đối chiếu, cấu hình hiển thị 4.236/4.530 mẫu CLEAN và để 346/1.449 mẫu vi phạm hiện mặc định. Bản thử cục bộ `D:\PTPM_HDV\models\loccoc-moderation-test-v1.2.html` dùng cùng ngưỡng.

**Nghiệm thu ngày 30/12.** Hai lượt Pixel 9 Android 17 qua Gateway và PostgreSQL đạt 32/32 mốc mỗi lượt. Post 20/20 gồm cả hai ca live, Gateway 19/19, Flutter 3/3, FastAPI 4/4 ca kiểm duyệt. Đã đối chiếu 218 bài và 0 bình luận sau dọn. Hồ sơ `D:\PTPM_HDV\models\loccoc-hsd-v1.0\reports\visobert-local-10e-01\demo-e07-20261230-175348-973\report\index.md` có video, ảnh, bảng điểm và báo cáo. Chưa có đánh giá trên người dùng thật. [Biên bản và giới hạn](docs/specs/comment-moderation-v3.md#nghiệm-thu-epoch-7) · [Hướng dẫn](docs/guides/moderation-epoch-07/readme.md)

**Mốc lịch sử auto-v1.** Phase 1–4 đã hoàn thành cho bản demo trước. Commit `49434db` ghi lại phiên bản đầu trên nhánh `feature/comment-moderation`. Nhánh `origin/data/comment-moderation-v2` chứa hai CSV và hai notebook cho thí nghiệm từ epoch 2. [Đặc tả và nghiệm thu](docs/specs/comment-moderation-v3.md) · [ADR-031](docs/adr/ADR-031-comment-moderation.md)

**LocCoc-HSD v1.0 đã hoàn thành 10 epoch trên GTX 1650.** Lượt `visobert-local-10e-01` khởi tạo từ ViSoBERT pretrained. Epoch 7 được chọn với 116/855 vi phạm lọt khi hiện 1.669/1.854 CLEAN trên validation. Test 5.994 câu đạt Macro-F1 73,78%, hiện 4.116/4.555 CLEAN và lọt 316/1.439 vi phạm. Thư mục `D:\PTPM_HDV\models\loccoc-hsd-v1.0` có bản chạy, đủ checkpoint và AdamW, báo cáo và ZIP mô hình. [Kết quả và dữ liệu](docs/specs/vihsd-loccoc.md#loccoc-hsd-v10) · [Notebook local](ai-service/notebooks/visobert_loccoc_hsd_v1_local_10epochs.ipynb) · [Notebook Colab](ai-service/notebooks/visobert_loccoc_hsd_v1_10epochs.ipynb)

- **Mô hình demo trước.** FastAPI dùng `duydotpy/visobert-vihsd-moderation` revision `a11680d4d8d3b423cdcd859c0ff7daeebec8620e`, giới hạn 128 token. Chính sách `auto-v1` của Post áp dụng ngưỡng 0,99 cho CLEAN và 0,90 cho OFFENSIVE/HATE. Trên 6.680 mẫu ViHSD test, Macro-F1 đạt 59,94% ở đầu ra mô hình và 44,02% sau chính sách. Chế độ mặc định cho hiện 3.567/5.548 mẫu sạch và để lọt 136/1.132 mẫu vi phạm. [Kết quả ViHSD](docs/specs/comment-moderation-v3.md#vihsd-test-sau-khi-chốt-cấu-hình)
- **Luồng đã tích hợp.** Flutter gửi bình luận qua Gateway. Post lưu phiên bản ở `UNKNOWN`, gọi FastAPI sau khi lưu, rồi áp dụng kết quả cho đúng phiên bản. CLEAN hiện mặc định, OFFENSIVE hiện khi mở rộng, HATE chỉ hiện khi chủ bài chọn **Xem tất cả** và mở từng bình luận. UNKNOWN chỉ hiện với tác giả khi còn truy cập được chuỗi. Post lọc quyền trước khi phân trang, đếm trả lời và truy cập bình luận con. [Hợp đồng API và migration](docs/specs/post-comments.md)
- **Nghiệm thu auto-v1.** Ngày 29/12, database `posts` đã áp dụng migration 004–007. Hai lượt trên Pixel 9 giả lập (Android 17) đạt ma trận hiển thị với ba vai trò, phân loại lại khi sửa, ẩn chuỗi, AI gián đoạn và khôi phục, cùng gửi lại một `requestId`. Lượt hai chạy sau khi khởi động lại các dịch vụ. Đã lưu video và xác nhận còn 218 bài sau khi dọn dữ liệu kiểm thử. [Biên bản Phase 4](docs/specs/comment-moderation-v3.md#kết-quả-nghiệm-thu-trên-máy-demo--29122026)
- **Kiểm tra lại auto-v1 ngày 30/12.** Post đạt 13/13, gồm hai ca gọi FastAPI với checkpoint demo thật. Gateway đạt 19/19 ca định tuyến nghiệp vụ, Flutter đạt 3/3 widget test bình luận và FastAPI đạt ca kiểm tra scope cùng hai lượt nạp checkpoint. Lần này xác nhận nghiệm thu Android và PostgreSQL qua log ngày 29/12. [Phạm vi kiểm tra](docs/specs/comment-moderation-v3.md#kiểm-tra-lại-trên-nhánh-hiện-tại--30122026)
- **Huấn luyện đối chiếu.** Lượt ViHSD gốc xuất epoch 2. Lượt ViHSD train tiếp đạt Macro-F1 dev cao nhất ở epoch 6, nhưng để lọt 108 vi phạm so với 90 ở epoch 2 khi cùng hiển thị 1.714/1.904 CLEAN. Bộ v2 có 1.520 câu đã rà, trong đó sửa 71 câu. Hồ sơ hiện có ghi nhận chạy thử quy trình riêng cho v2 với mô hình nhỏ. [Dữ liệu và mốc so sánh](docs/specs/vihsd-loccoc.md#thử-nghiệm-từ-epoch-2)
- **Lượt Colab mới nhất.** ViHSD + v2/v3 bổ sung 4.520 câu tổng hợp, train epoch 3–7 trên Tesla T4. Epoch 4 tốt nhất của nhánh mới nhưng lọt 51 OFFENSIVE và 49 HATE trên dev, so với 44 và 46 của epoch 2 ở cùng độ hiển thị CLEAN. Với ngưỡng khóa, tổng vi phạm lọt tăng từ 273 lên 302 trên test và từ 253 lên 276 trên unseen. Epoch 2 là mốc nghiên cứu cho mục tiêu khoảng 90% CLEAN. Mốc đánh giá thời điểm đó dùng `auto-v1`. [Kết quả Colab](docs/specs/vihsd-loccoc.md#kết-quả-lượt-vihsd--v2v3)
- **Còn mở.** Chưa có đánh giá trên tập bình luận LocCoc thật được gán nhãn độc lập hoặc đối chứng ViHSD cùng số bước cho lượt v2/v3. Notebook và báo cáo Colab nằm trong `D:\PTPM_HDV\models\loccoc-e2-v2v3-clean90-01`. [Điều kiện đánh giá ứng viên](docs/specs/vihsd-loccoc.md#đánh-giá-ứng-viên-trước-khi-triển-khai)

## Bình luận bài viết (2026-12-29)

- Post lưu bình luận và một cấp trả lời với quyền chủ bài và bạn bè. Flutter mở danh sách từ bảng tin. Tác giả được sửa, xóa và chủ bài được ẩn. Xem [hợp đồng API và migration](docs/specs/post-comments.md) và [ADR-030](docs/adr/ADR-030-post-comments.md).
- Bảng tin và hộp bình luận hiển thị tổng `CLEAN` và `OFFENSIVE` đã duyệt, gồm trả lời trong các chuỗi đủ điều kiện. Flutter cập nhật tổng sau thao tác bình luận. [Hợp đồng số đếm](docs/specs/post-comments.md#api)

Các đường dẫn `docs/reports/2026-*` bên dưới trỏ tới bản cục bộ. [Hướng dẫn báo cáo và dữ liệu đối chứng](docs/reports/README.md)

## Cached HTTP and Android follow-up (2026-12-16)

- The later `docs/reports/2026-12-16-b2-http-flutter.md` supersedes the earlier single-viewer HTTP decision for this test scope. First-page viewer/session SQL drops from five statements to two. All 2,000 validated warm reads passed, maximum paired p95 ratio 1.040x at 25 viewers. A fresh before-edit replay also passed, so do not attribute the full change to code. B2 publish p95 ratio was 1.464x (not graph-only). Keep B0 as default.
- Separate development processes returned 80/80 ready pages for two demo logins. Android debug emulator rendered 22/22 suggestion pages; warm time to first visible account p95 1,349 ms, no release-device or production claim. `docs/reports/2026-12-16-b2-http-flutter.json`

## SNAP friend ranking and preparation latency (2026-12-16)

- Replayed Stanford ego-Facebook splits 3101–3105. All 270 paired B0/B2 rows match the previous results. B2 recovered 1,738 additional directed labels in the top 10 and raised macro nDCG@10 from 55.53% to 57.71%. The largest gain was in the 1–5 friend group. These are static graph results. No live exposure or acceptance data was collected.
- UserService now groups two-step prefixes before expanding the last hop. For the SNAP viewer with 20 friends and 266 two-hop candidates, B2 warm three-hop p95 went from 210.00 to 31.05 ms over 100 sequential samples per version. Flutter retries an empty preparing page after 2, 4 and 8 seconds, with manual retry retained. The algorithm default, API, and service configuration are unchanged.
- All 3,826,502 B0/B2 positions matched NumPy across 4,039 viewers. Batched PostgreSQL mutual previews reduced B2 cached page-20 p95 from 81.09 to 50.94 ms on the 55-user fixture. The 1.1× HTTP gate still failed in both orders. Keep B0 as default. After batching, 130 unit tests, 79 Discovery/Social integration tests, 48 reverse-order Social checks, 15 Python tests and 45 Flutter tests passed. `docs/reports/2026-12-16-snap-runtime.json`
- `docs/reports/2026-12-16-snap-b0-b2.md` · [Decision](docs/adr/ADR-029-discovery-three-hop.md) · [Replay steps](evaluation/friend_recommendation/README.md#paired-b0b2-replay-and-full-viewer-comparison)

## Object-aware Moments ranking (2026-12-15)

- Post now parses Vietnamese and English object mentions and reranks the first 50 eligible hybrid candidates using current labels and metadata. The new default schedules background descriptions for new semantic uploads unless explicitly disabled. On 160 COCO val2017 photos, Top-1 rose from 38/50 to 43/50 and nDCG@10 from 0.674 to 0.766. All 22 empty intents still returned photos. Warm Gateway replay p95 rose from 55.28 ms to 86.03 ms. `docs/reports/2026-12-15-object-reranking.md` · [Configuration](docs/specs/moments/object-reranking.md)

## Natural image search evaluation (2026-12-15)

- COCO128 yielded 126 matched image/annotation pairs and 144 Vietnamese queries across 72 intents. The 20-image Gemini subset returned all 12 relevant query-image pairs in the first five positions, but returned images for all three empty intents. The previous RRF cutoff rejected all seven answerable queries. An exploratory concept-based reranker improved one top-three result. Keep hybrid and test soft promotion plus query-level abstention on independent albums. `docs/reports/2026-12-15-coco-search.md`

## Smart image search evaluation (2026-12-14)

- Rechecked `food`, `đồ ăn`, and `bike` for `snap_demo_044`. The regular Gateway returned empty metadata-only results at the app's Redis cap of 100 reservations per UTC day. An approved isolated run used five additional Gemini calls and put the intended image first for all three queries. Two assets were indexed, one was failed, and each hybrid response still included one distractor. `docs/reports/2026-12-14-demo-044-search-recheck.md`

- The live Pixel 9 smoke imported 20 photos into Android MediaStore, uploaded a cat photo through LocCoc under the active `ngoclinh_hn` session to the evaluation database, verified its native Gemini 768-vector in Qdrant, and found it with `meo` in the app. The separate Gateway run used `snap_demo_044` for two uploads and ranked the bike ahead of the salad in five repeated `xe đạp` requests. The Gemini daily counter reached 100/100. `docs/reports/2026-12-14-pixel9-gemini-live.md`

- Implemented an opt-in background Gemini description job, versioned PostgreSQL labels, subject/category retrieval, weighted RRF and a configurable result cutoff. Applied migrations only in disposable Post databases for these tests.
- Two disjoint 240-image CIFAR-100 galleries with 90 query forms and a 20-image Gemini pilot informed the comparison. On 10 additional Gemini queries, baseline nDCG@10 was 0.997, adding labels scored 0.884, and the cutoff scored 0.250 after returning empty for 2 of 4 queries with answers. The current hybrid pipeline remains the selected operating configuration. `docs/reports/2026-12-14-smart-image-search.md` · [Reproduction](evaluation/image_search/README.md)

## B2 SNAP local app demo (2026-12-13)

- Applied UserService migration `1797120000000` to the local `users` database and configured local UserService for `aa_pool_v1`. Seeded 55 SNAP profiles and 202 friendships through PostgreSQL, with two dedicated local sign-ins for checking the two recommendation directions.
- Authenticated Gateway reads returned all 48 expected recommendations in B2 order for `snap_demo_004`, with `snap_demo_044` first and the inverse suggestion available. Built and launched the LocCoc debug APK on the local Pixel 9 emulator, with ADB port reversal to Gateway `8080`. Demo credentials are in a Git-ignored local file.

## 14-day recommendation dismissal (2026-12-13)

- Dismissal suppresses a suggestion for the viewer for 14 days. Repeating an active dismissal preserves its expiry.
- UserService migration `1797120000000` caps existing active dismissals at 14 days from the original `created_at`. The rerun passed 80 integration tests, 129 UserService unit tests and 13 Python tests. All 16 SNAP Gateway action snapshots reproduced. `docs/reports/2026-12-13-b2-snap-social.md`.

## B2 SNAP friendship actions rerun (2026-12-13)

- Reproduced the five SNAP splits. B2 nDCG@10 reached 57.71% against 55.53% for B0, with candidate recall and full top-10 coverage unchanged.
- Added a reproducible 55-profile, 202-friendship slice from SNAP train seed 3101. Authenticated Gateway tests verify dismiss, cancel, reject, block, unblock, accept, unfriend, privacy and feedback expiry. Cached top-10 reads succeeded in 100/100 attempts across two runs, with p50 31.75–33.08 ms and p95 42.62–48.71 ms.
- An initial full-graph three-hop query exceeded the 3-second transaction limit. The isolated rerun passed the full-graph oracle checks and completed 180 plan-cold samples across B0/B2/B3 with zero measured errors. `docs/reports/2026-12-13-b2-snap-social.md` and [reproduction](evaluation/friend_recommendation/README.md#b2-friendship-actions-on-a-snap-training-slice).

## Adamic–Adar recommendation implementation and evaluation (2026-12-13)

- Implemented B2 `aa_pool_v1` and B3 `aa_retrieve_v1` as opt-in background graph rankers. Keep `cn_v1` as the source default and rollback route. Each AA variant has separate Redis and cursor namespaces. Cache publication verifies generation and lock ownership. PostgreSQL applies final eligibility and mutual visibility.
- On SNAP seeds 3101–3105 B2 improved nDCG@10 by 2.178 percentage points, Precision@10 by 0.947 points and Recall@10 by 2.094 points, with B0 candidate recall and full-10 coverage preserved. B3 was only 0.014 points ahead on nDCG. The independent SocioPatterns survey graph also favored B2/B3. Historical split hashes and ranker metrics reproduced.
- NumPy and NetworkX agreed with direct Neo4j Cypher in disposable test environments. Real authenticated Gateway, PostgreSQL, Redis and Kafka exercises covered refresh, versioned sessions, privacy and rollback. Both AA variants met warm query and ready HTTP limits; B2 had mixed plan-cold p95 results across the initial and confirmation measurements. Product deployment/configuration/secrets were untouched.
- [ADR-026](docs/adr/ADR-026-adamic-adar-recommendations.md), `docs/reports/2026-12-13-adamic-adar.md` and [reproduction commands](evaluation/friend_recommendation/README.md). Raw graphs and detailed outputs stay under Git-ignored evaluation directories.

## Offline SNAP friend recommendation evaluation (2026-12-13)

- Added ADR-025, evaluation specification and isolated NumPy benchmark under `evaluation/friend_recommendation/`, with cross-platform npm launchers. Official SNAP combined archive (4,039 anonymous nodes, 88,234 undirected edges) downloaded and pinned by SHA-256; raw data/splits/per-user artifacts remain in Git-ignored evaluation directories. No product records, service configuration, secrets, deployed ranking or public endpoints changed.
- Fixed three 80/20 edge splits (seeds 42, 2026, 2027): 70,588 training / 17,646 hidden edges per split, evaluating all hidden-edge endpoints including training-isolated users. Reproduces current two-hop-first / three-hop-fill / 500-cap topology ranking under all-nodes-eligible assumptions, with deterministic UUID ties. Compares global/candidate random, Common Neighbors, Jaccard and Adamic-Adar; the latter rankers share the current candidate pool.
- Current macro mean Precision@10=0.351548, Recall@10=0.486823, nDCG@10=0.556097; Adamic-Adar=0.360319 / 0.506132 / 0.576882. Candidate recall@500 mean=0.979290. These are static hidden-link reconstruction results, not acceptance probabilities or general LocCoc accuracy. No test-set tuning or production algorithm change.
- Verified 8 evaluation tests (including independent simple-path oracle, split leakage, hand metrics and set-based ranker formulas), 29 existing discovery tests, Ruff and diff checks. Two complete three-seed runs reproduced exact splits, metrics and degree strata. Artifact/source hashes, CSV counts, metric bounds and SVG XML validated.
- Docker daemon unavailable: direct Neo4j/Cypher/API equivalence and end-to-end performance remain unverified. SNAP lacks timestamps, blocks/privacy/cooldowns and representative LocCoc behavior. Official landing page has no explicit reuse license; related Zenodo archive labels its own copy CC0. Documented provenance/citation without inferring blanket redistribution rights.
- Report and aggregate JSON/CSV/SVG: `docs/reports/2026-12-13-friend-recommendation-snap.*`. Reproduce via `npm run test:evaluation:friends`, `npm run evaluate:friends` (add `-- --download` if archive absent); export with `ai-service/.venv/Scripts/python.exe evaluation/friend_recommendation/export_report.py`.

## Newest-first feed and phone image lookahead (2026-11-18)

- User confirmed newest-first ordering. Superseded own/friend/unseen buckets with `coalesce(captured_at,created_at) DESC,id DESC`; seen is informational only. Added response `capturedAt`, matching mobile displayed date, and versioned `time-v2` keyset cursor. Old cursors return 400 and use the existing mobile refresh recovery. See ADR-023 and docs/specs/ranked-feed.md.
- Added asynchronous current-plus-two image prefetch immediately after metadata and on pager changes, one background batch at a time. Rapid swipes follow the latest window; failed warmups do not fail metadata or mark views. Starts page retrieval four posts before the boundary. Uses the existing six-image session preview cache.
- Verified 22 Java and 17 Flutter tests; six feed tests additionally passed on PostgreSQL 17 in an independent disposable container (removed). Checks cover 35-photo capture-vs-upload ordering across pages, seen writes, snapshot exclusion, legacy cursors, bounded prefetch, cached reverse swipes and early pagination. Focused Flutter analyzer and diff check clean.
- Live process on 8089 was still PID 29436 from 08:20. Normal Maven packaging could not repackage the in-use JAR, so built a full Boot JAR in ignored logs/feed-runtime-build-20261118. Applied the checked SHA-256 copy and restarted only Post through scripts/start-post.mjs; new JVM PID 27156, launcher/runtime record in logs/feed-updated-runtime.json. Startup preserved semantic enabled/credentials configured; unauthenticated feed remains protected.
- Built APK with the existing LAN gateway `http://10.251.43.53:8080`, installed with `adb install -r -t` on physical device 69ifauirprauypyh at 09:27 +07 (success), and launched the app. Data/session storage preserved; previous APK is backed up in ignored logs/mobile-before-prefetch-20261118.apk. No login token was transferred over ADB. Actual authenticated Wi-Fi download speed still requires observation on the phone.

## Share existing test photos with friends (2026-11-18)

- User requested making the private test photos visible and asked why no privacy selector exists in the app. The existing model supports PRIVATE (gallery `/moments`) and FRIENDS (social `/posts/photos`), not anonymous/global PUBLIC. Seed/evaluation uploads used `/moments`, which sets PRIVATE in the service; no mobile visibility selector is implemented.
- Applied a guarded transaction to exactly 32 active, undeleted PRIVATE photos owned by `ngoclinh_hn` (`cfd428d1-a06a-4346-96ee-3514a5a77217`), changing only visibility to FRIENDS. Saved before/after metadata in ignored `logs/test-photo-visibility-{before,after}-20261118-090433.json`. Verified IDs, owner, state, index status, asset ID/version and creation timestamps unchanged; owner now has 34 active FRIENDS photos. No other accounts/photos or global defaults changed.
- This data update takes effect on the next feed refresh without restarting any server. The image-performance code update described below still requires its separate backend/mobile rollout. The app continues paginating feed results at 20 per page.

## Friend photo loading on a physical phone (2026-11-18)

- Confirmed the intended account is `duc_anh_ng`. Its three active, nonblocked friends are included in the audience. At measurement, feed returned all three eligible posts (two by a friend, one own); 32 PRIVATE test photos are correctly excluded. User confirmed new friend posts are visible and narrowed the issue to slow image loading.
- Local gateway measurements: audience 18ms, feed 17ms, PNG media 39–84ms; the largest original was 2,186,458 bytes. Phone APK targets LAN gateway `10.251.43.53:8080`; public HTTP connectivity from the USB-connected phone works. Authenticated phone throughput was not measured: automatic review rejected transferring a diagnostic token over ADB, and no token was sent to the device.
- Added optional protected JPEG feed rendition (`?preview=true`, max 960px, quality 0.82), keeping original PNG, private visibility and AI input unchanged. Flutter shares/bounds downloads to six in-memory images per feed instance; refresh/dispose/friend changes/session checks clear them, and failed requests remain retryable.
- Verification: Java 17 tests, Flutter 13 tests, gateway 6 tests passed; focused Flutter analyzer clean. No deployment or phone installation performed; restart Post and rebuild/reinstall Mobile to activate. See docs/reports/2026-11-18-friend-photo-loading.md.

## Search recovery for IDE starts (2026-11-18)

- Reported `người`=1 and `people`=0 matched caption-only results exactly. All 33 photos/points remained active/ready; today's provider usage was 0, so budget exhaustion was not the cause. Post was started from IDE without the Node launcher's local AI protocol inheritance, defaulting the semantic branch off.
- Added a Spring environment postprocessor inheriting only four missing local protocol values for IDE/Maven starts, preserving explicit/blank configuration and skipping production profiles/opt-out. No provider keys or budgets are imported and no secrets/.env values changed. Added safe availability reasons/startup diagnostics and clearer caption-only empty messaging.
- Translation failures now retain image search through the original query; hard budget failures remain closed. Owner-scoped completed-query cache precedes translation and coalesces concurrent identical requests; fallback cache expires in 30 seconds.
- Python 107 passed; Java 81 passed/2 skipped; Flutter 7 related tests passed and analyzer clean. Isolated full JAR built, SHA-256 copy verified, Post/AI restarted; startup confirms semantic enabled. Authenticated internal AI API: both queries HTTP 200 with 33 candidates, date filter returned the correct 6, repeated query cached (11 ms), AI readiness 200. Four provider reservations, no image uploads/reindexing, quota changes or data deletion. Public mobile session not exercised by the diagnostic harness. See docs/reports/2026-11-18-search-semantic-recovery.md.

## English visual queries and fuzzy original captions (2026-11-17)

- User requested automatic search-results scroll-to-top, English normalization for visual queries, and fuzzy caption matching in the user's original language. Implemented ADR-022/spec without changing image embeddings or public routes.
- Python translation uses `gemini-3.1-flash-lite` via the existing explicitly configured embedding credential, bounded owner-scoped cache and existing query/daily/monthly budgets. Fixed provider minimum 10-second transport deadline while retaining the shorter application timeout; real translation returned `người -> person`. Original text remains in Mobile/Post and captions remain unchanged.
- Post now performs accent-insensitive bounded fuzzy caption/tags/place matching, including older matches beyond the first 200 eligible rows, with owner/date/state filters and final rehydration. Mobile scrolls successful new searches to top and ignores stale responses without changing input text/selection.
- Verification: Python 105 passed; Java 74 passed/2 skipped; Flutter 7 related tests passed and focused analyzer clean. On the same 20-photo diagnostic, native-768 vector-only Precision@3 improved from 0/3 (`người`) to 2/3 (`person`), but a mountain still ranks first. No general relevance guarantee. Six additional provider reservations; no image reindexing, key changes or quota increases. Recovered a locked normal Maven packaging attempt with an isolated full-JAR build, verified its copy by SHA-256, and restarted only Post/AI through existing launchers. AI liveness=200 and Post unauthenticated Moments=401 verified. See docs/reports/2026-11-17-english-query-fuzzy-caption.md. Backend is updated; hot-restart/rebuild Mobile to apply the scroll behavior.

## Memories gallery pagination (2026-11-17)

- Diagnosed Home showing more own photos than Memories: the database has 33 active managed photos, but the Memories tab fetched only the first 20 and discarded `nextCursor`.
- Added “Xem thêm kỷ niệm” to append remaining pages, deduplicate IDs, prevent concurrent load-more requests and retain loaded photos/cursor on failure for retry. Refresh resets to the first page.
- Verification: reproduced missing pagination before the fix; all 14 related Flutter tests pass, including 20-to-33 pagination and a failed-page retry. Targeted Flutter analysis reports no issues. The running mobile app needs reload/rebuild to use this source change; no database or media records were changed.

## Dimension and temporal evaluation (2026-11-17)

Authorized live experiment downloaded/uploaded 20 additional photos through
Gateway, tested 1536 then 3072 on the same album/assets and compared exact scores.
Mean nDCG@5 on seven core queries: 1536=0.7246, 3072=0.7773; normalized 768 MRL
prefix control also 0.7773 (not a full independent native-768 API benchmark).
Broad Vietnamese `người` and no-answer still fail; an English photo-of-person
probe ranks portraits correctly. Dimension alone is insufficient. Runtime stays
768; all 33 photos are ready, both experimental collections retained, new test
images backfilled with MRL prefixes. No old data was deleted.

Added selectable 768/1536/3072 dimensions with profile/schema validation and
Vietnamese prompt day/week/month/range parsing. All 16 live temporal cases passed,
invalid date API cases returned 400. Java: 69 passed/2 skipped; Python: 91 passed.
User approved temporary daily cap 150 after reaching 100; two nonsecret override
fields expire at 2026-11-18T00:00:00+07:00, leaving the base cap and usage counters
intact. See docs/reports/2026-11-17-dimension-and-date-evaluation.md and the visual
review in logs/moment-dimensions/visual-review.html.

## Smart Moments relevance assessment (2026-11-17)

Follow-up live evaluation confirmed functioning ingestion does not imply search
quality. On the 13-image corpus, `xe` ranks flowers/coffee above the bicycle;
`người` ranks the actual footballer tenth in hybrid search. Specific queries
`xe đạp`/`cầu thủ bóng đá` rank their intended images first in vector-only exact
search. Current retrieval returns every candidate, discards cosine scores and
uses uncalibrated RRF over substring/date-ranked metadata. Evaluation/report only:
no runtime algorithms, environment or indexes changed. Recommended next steps:
query/ranking evaluation, grounded visual tags/captions, bounded reranking and
calibrated rejection. See docs/reports/2026-11-17-moment-search-quality.md.

## Smart Moments search recovery (2026-11-17)

Live diagnosis after Java unification found 13 active images pending with zero
index-job attempts and zero Qdrant points. Python's local semantic configuration
was enabled, but Post's launch did not inherit its flag/service credentials, so
visual searches degraded to metadata-only and could not find dogs/cats absent
from captions. `npm run start:post` and the local stack launcher now share the
allowlisted internal protocol settings through `scripts/start-post.mjs`; explicit
Post configuration wins and Gemini keys/budgets stay with Python. No secret/env
files were edited. Restarted local Post and resumed the existing durable jobs;
all 13 images reached ready, all index jobs completed, and Qdrant contains 13
points. Existing 5-RPM ingest limits were preserved throughout recovery.
Live Gateway searches for `chó` and `mèo` with `requireSemantic=true` returned
hybrid/available, with the corresponding seeded image ranked first. Regression
checks: 5 local configuration tests and all 86 Python tests passed. See the
current deployment guide in docs/specs/unified-post-moments.md. Direct Maven/IDE
launches still require their own explicit semantic settings.

## Chat database environment setup (2026-11-17)

Chat provisioning already exists in docker/postgres/init-databases.sh (fresh
PostgreSQL volumes) and init-chat-database.sh (additive setup for existing
volumes). Both create the fixed chat_service role and configured chat database
without changing an existing role password. Root CHAT_DB_NAME/CHAT_DB_PASSWORD
must match chat-service/.env; service DB_PORT must match POSTGRES_HOST_PORT.
Added the missing local root fields without changing existing secret values,
clarified both env examples and documented PowerShell/Bash helper commands.
At initial setup, no database provisioning or migration was run; the user filled
credentials afterward. Follow-up verification found the chat role/database existed
but the stored role password differed from both matching env files. With explicit
user approval, synchronized only the chat role password to chat-service/.env and
successfully ran pnpm db:migrate:chat. Verified a service-role connection and the
conversations, conversation_members, messages and migration tables. Existing data
and environment secret values were preserved.

## Unified Python AI (2026-11-17)

`ai-service/app/enhancement` replaces Nest `ai-enhancement-service`, preserving
NhanTr's original fixed image filters and `/ai/images/enhance` contract. One
Python process on 8087 owns enhancement plus internal embedding/search. Gateway
AI_SERVICE_URL now targets 8087 and injects configured AI_SERVICE_TOKEN for the
fixed image route; Java's internal AI URL remains unchanged. Image generation
has its own feature flag, key/model and Redis budgets. Existing local secrets
are not modified; configure the updated examples before enabling the feature.
Verification: 86 Python tests, 54 Gateway E2E, workspace build and real isolated HTTP/Redis/PostgreSQL/S3/Qdrant checks passed; Docker built and offline smoke-tested. See docs/reports/2026-11-17-unified-ai.md, docs/specs/unified-ai.md and docs/adr/ADR-020-unified-python-ai.md.

## Compose consolidation (2026-11-17)

Root `compose.yaml` is the single deployment entry point. Duplicate standalone
media/Neo4j files were removed; services, pinned images, port mappings and volume
keys remain the same. Profile `moments` includes SeaweedFS and runs Java Post +
Python AI. No separate Nest Moments runtime remains. Legacy ignored local files
are archived under `logs/retired-moment-service-*`. Current instructions are in
README and docs/specs/unified-post-moments.md; older entries below are history.

## Current change: unified Java Post/Moments (2026-11-16)

On `feature/smartly-seeking-moments`, merge `b264cd6` incorporated main `01aefa1` before unification. Java `post-service` (:8089) now owns `/posts` and `/moments`, S3 display images, private gallery, feed/reactions, hybrid search, durable indexing/erasure and account-deletion fences. Python AI (:8087) remains internal and enhancement (:8082) remains separate. Nest Moments and its deployment scripts are retired; source history remains in Git. Gateway ignores obsolete MOMENT_SERVICE_URL.

Deployment requires the additive Post migration and coordinated backend/mobile update. Legacy private data is copied only by an explicit dry-run/apply importer; source DB/bucket and local secrets are untouched. See [current guide](docs/specs/unified-post-moments.md) and [ADR-019](docs/adr/ADR-019-unified-post-moments.md). Verification: Java/PostgreSQL/S3/Python/Gateway/Flutter passed; see `docs/reports/2026-11-16-post-moments-unification.md`. Live personal-data migration has not been applied. Earlier entries below describe historical states.

# LocCoc Project Context & Knowledge Base (Admin & Payment Module)

### 2026-11-16: Repository presentation cleanup

- Removed Edge presentation scratch/cache and generated deck/slide artifacts,
  nine duplicate processed PNGs and eight root Flutter build/test logs.
- Moved Home/Profile mockups, screenshots, source crops and generator inputs into
  docs/design; generator now uses portable paths. Flutter packaged assets remain.
- Archived the obsolete H2 data/posts.mv.db outside the repository with verified
  SHA-256. PostgreSQL configuration/data are unchanged. Removed run.txt; its LAN
  Flutter command is already documented in MobileApp/README.md.
- Untracked IDE configuration while preserving the local .idea directory.
  Ignore rules now exclude scratch output and local H2 files.
- Retained only postman/LocCoc IAM - API Gateway.postman_collection.json (62 unique
  endpoints), without changing its contents; updated current documentation links.
  Lockfiles, quest.txt and other items awaiting consolidation remain untouched.


### 2026-11-16: Remove residual experimental AI directories

- Confirmed ai-service-2 has no tracked source or remaining files; removed its
  empty local directory tree left after merge. Python runtime remains ai-service;
  ai-enhancement-service is the separate NestJS image-filter runtime.
- Consolidated Python ignore rules and removed obsolete ai-service-2 entries.
  Other cleanup candidates were inventoried only; no app assets, runtime data,
  design references, secrets or existing environments were removed.


### 2026-11-16: Resolve smartly-seeking-moments merge with main

- Preserve Moments' hardened Python runtime in ai-service; relocate main's NestJS
  image filters and tests to ai-enhancement-service. Preserve Chat, Post, camera
  publishing, scoped Moments gateway routes and both password-session validations.
- Post defaults to 8089 to coexist with Python AI :8087 and Moments :8088;
  image enhancement remains :8082. Existing ignored envs/processes are unchanged.
- Removed superseded ai-service-2 conflict remnants and incoming Python bytecode.
  Final service boundaries and manual override notes: ADR-017 and
  docs/specs/ai-services-coexistence.md.
- Verification passed: frozen offline pnpm install and complete workspace backend
  build; Gateway 6 unit + 47 E2E tests, then 16 targeted E2E including the added
  Moments root/query regression; AI enhancement 60 unit + 13 E2E; Moments 13 unit;
  Chat 5 unit; Python AI 32 tests + Ruff; Spring Gateway 22 and Post 15 Maven tests
  (Post uses -Dmaven.compiler.proc=full on JDK 24). Flutter analyzer is clean and
  all 328 Flutter tests pass, including combined password-session regressions.
  Compose configuration validates. No external AI/payment calls or migrations.
  Existing main documentation retains pre-existing whitespace warnings.


### 2026-11-15: Full-project verification

- Executed current-checkout build/test/static checks: 754 tests passed, 2
  Notifications integration tests failed because their fixture omits the
  SmartDiscovery migration providing lock_social_pair. Production User migration
  list includes it; this is not evidence of a missing production function.
- TypeScript workspace build, backend lint, dashboard production build, Python
  Ruff/pip consistency, Flutter analyzer and Android debug APK build pass.
  Dashboard lint fails with 8 errors / 45 warnings. Flutter: 279 tests pass.
- Admin/Payment default Maven builds fail on active JDK 24 without Lombok
  annotation processing; both package successfully with -Dmaven.compiler.proc=full.
  Neither module has source tests. No business code/build config was changed.
- Code review identified missing Admin/Billing authorization boundaries, IAM UUID
  versus billing Long mismatch, concurrent payment-idempotency gap, dashboard RAM
  mutations/mock fallback and missing Admin/Payment Tier synchronization.
  These source findings are distinguished from runtime reproduction in the report.
- Added scripts/verify-iam-notifications-media.mjs for disposable PostgreSQL/S3
  Auth/Notifications/media tests. Test resources were cleaned; existing services
  and environment files preserved. No new live Gemini or PayOS calls.
- Full results and limits: docs/reports/2026-11-15-full-project-audit.md.

### 2026-11-15: Moments/AI live verification and separate chat branch tests

- User confirmed the requested “post-service” means the current `moment-service`.
  Current checkout passed 32 AI tests + Ruff, 13 Moments unit tests, 10 isolated
  integration tests, 1 Redis quota concurrency test and 2 Gateway routing tests.
- Started Auth :8000, Gateway :8080, unified Python AI :8087 and Moments :8088
  using existing configuration; left these local services running. Real
  Gateway/Auth/private-S3/Gemini/Qdrant upload/search/ACL/delete acceptance passed
  using synthetic fixtures, with exactly 2 additional dedicated-key provider
  reservations and no retry. Fixture deletion completed. Documented cumulative
  request totals are now legacy key 2 / dedicated embedding key 6, excluding any
  activity outside the recorded runs. No legacy-key calls or secret edits.
- Chat source is absent from this checkout but exists on `chat-service` at
  e96410ad5cfe36c45d86f736dddbca5e6480d07d. Verified an isolated archive without
  switching/merging branches: builds, 5 chat configuration tests, 27 real
  PostgreSQL/HTTP/Socket.IO integration tests and 6 Gateway chat/posts tests pass.
  Auth/User responses were fixtures there; chat is not integrated or running in
  the current branch. Combined current-branch acceptance remains unverified.
- Additional Java PostService coverage on that archive passed 15 Maven tests
  and real PostgreSQL/PNG Gateway lifecycle checks. Temporary containers and
  processes were cleaned. Full evidence, commands and observed limitations:
  docs/specs/moments/reports/2026-11-15-runtime-verification.md.

### 2026-11-14: Unified Gemini moment-search runtime (supersedes plan below)

- Local activation subsequently authorized and executed: independent `moments`
  DB/role + migration and private `loccoc-moments-private` bucket created; matching
  new AI service credentials saved only in ignored service .env files and flags
  enabled. AuthService :8000, Nest Gateway :8080, AI :8087 and Moments :8088 are
  running in hidden background processes; launcher/logs: scripts/start-moments-local.ps1
  and logs/moments-local/. Existing UserService :8081 was preserved.
- Live local Gateway -> real Auth/JWT -> Moments -> private S3 -> Gemini/Qdrant
  verification passed using two synthetic accounts and one generated image;
  owner/tenant rejection, upload/pending/ready, Vietnamese semantic-only candidate
  retrieval, authenticated read, immediate deletion and external cleanup checked.
  Fixtures were tombstoned through real account authority. This added exactly two
  provider requests; cumulative calls are now legacy paid key 2 / dedicated key 4
  (6 total), no retries. Live artifact: logs/moments-local/live-verification-3118381f-38b4-4993-9db0-b9a6c7fb0981.json.

- Consolidated Python runtime into ai-service; deleted ai-service-2, local-model
  code, download scripts and GPU dependencies. Existing ignored ai-service/.env
  retained. An initial smoke used existing GEMINI_API_KEY for exactly two requests
  (synthetic image + text, no retry; valid 768-dimensional vectors). User clarified
  that legacy key is paid and must not be used. Added blank GEMINI_EMBEDDING_API_KEY;
  runtime now exclusively uses it, with no legacy/Google-key fallback. User then
  filled/authorized the dedicated key; its own two-request smoke passed. Total
  Initial delivery calls were legacy paid key 2, dedicated key 2; activation added
  two dedicated-key requests, bringing current totals to 2 / 4. No retries. Billing
  amounts were not measured. No additional live tests are scheduled.
- Added moment-service with independent PostgreSQL metadata/durable job outbox,
  private S3 images, RS256 + live account authority, lease/version/final ACL checks,
  retries, staged cleanup, account-deletion projection, hybrid search and visible
  metadata fallback. Public /moments on both gateways; no public AI route.
- Flutter has opt-in gallery/upload/search/filter/index state/fallback/session
  fencing. Restored the already-imported but missing account_security.dart model
  to unblock compilation; narrowed the global model-directory ignore rule.
- ADR-016 records PostgreSQL polling-worker and authenticated image read-through
  choices. Original ADR-015/spec/backlog are historical inputs; authoritative
  verification/limits: docs/specs/moments/reports/2026-11-14-runtime.md.
- Existing local environment is now activated after explicit user authorization:
  scripts/configure-moments-local.mjs --apply completed successfully, service
  credentials/DB/private bucket configured and flags enabled. Android debug APK
  built with --dart-define=MOMENTS_ENABLED=true at MobileApp/build/app/outputs/flutter-apk/app-debug.apk.
- Verification passed: 32 Python regressions, 13 MomentService unit tests,
  10 real-dependency Node integration tests + 1 Redis concurrency test, 9 targeted
  Nest Gateway E2E and 21 Spring Gateway tests. TypeScript workspace and CPU image
  build/import checks pass; Flutter full regression 278 passed, followed by 5
  final moments UI/client tests; analyzer clean. Disposable containers removed.
- Live quality/load, private-data/free-tier suitability, production credential/TLS,
  drift/reindex/restore and workload SLO gates remain open; no production claim.

### 2026-11-14: Gemini API moment-search design and remediation plan

- At the user's request, revised ADR-015/spec from self-hosted SigLIP/Jina to
  Gemini Embedding 2 API Paid Services, 768 dimensions and Qdrant. Keep
  ai-service-2 as a CPU-only async provider adapter/index worker; MomentService
  owns its PostgreSQL metadata, private object lifecycle and authoritative ACL.
- Added docs/specs/moments/gemini-implementation-and-remediation-plan.md:
  provider/config/data/event contracts, F01–F16 remediation backlog, M0–M7 tasks
  with dependencies/DoD, fake/live test separation, budget/quota/retry handling,
  reindex/blue-green migration and safe metadata-only rollback.
- Explicitly changed the proposed cache-miss API latency gate to p95 <=1500ms /
  p99 <=3000ms; cache-hit p95 <=200ms, 100k/C=20 with sufficient actual quota.
  These are unmeasured design targets; the former <200ms cache-miss gate is
  superseded for this API design, not reported as achieved or silently retained.
- Updated AI/root READMEs to distinguish the target plan from legacy Jina code.
  Historical assessment below is superseded only for provider/runtime/SLO choice.
- Documented external processing, Paid Services retention limits and current
  Developer API audience restrictions to resolve before real-data rollout.
- Documentation only: source vulnerabilities remain open; no API keys/secrets,
  runtime code, infrastructure, paid API calls or existing mobile edits changed.
- Documentation verification: relative Markdown links, code fences, new-document
  whitespace and git diff whitespace checks passed; no feature tests/benchmarks run.

### 2026-11-14: Mobile application display name

- Changed the Android launcher label and iOS CFBundleDisplayName/CFBundleName
  from Flutter scaffold names to LocCoc, matching the existing in-app branding.
- This is a display-name configuration change; installed applications receive
  the new launcher name after rebuilding and installing the updated binary.

### 2026-11-14: Smart moment search architecture assessment and decision

- Reviewed the supplied research/PoC brief against ai-service-2, both Gateways,
  Compose and existing profile media boundaries. Recorded ADR-015 and
  docs/specs/moments/smart-moment-search.md with findings, design, test matrix,
  acceptance gates and dependency-ordered implementation tasks.
- Direction: own-photo MVP; dedicated NestJS MomentService/moment_db, private
  S3-compatible bucket, transactional outbox/Kafka indexing, Qdrant as derived
  index, metadata-assisted retrieval and final authoritative ownership checks.
- Selected SigLIP 2 Base as the implementation/benchmark default, pending measured
  Vietnamese quality and load gates. Jina CLIP v2 is an optional comparator only
  where license permits; its downloaded weights are CC BY-NC 4.0, not the default
  for unrestricted commercial self-hosting. No production-readiness claim.
- Existing PoC blockers include unauthenticated client-selected owner, cross-owner
  point-ID collision, arbitrary URL fetch, blocking inference, misleading health,
  missing lifecycle/date filtering and mismatched/incomplete Gateway integration.
- GPU inventory: GTX 1650 / 4096 MiB. The AI .venv reports Python 3.13.5 and lacks
  package metadata for torch/transformers/qdrant-client/FastAPI. Local model files
  do not establish runnable readiness. No model/semantic/load benchmark was run.
- Documentation-only assessment: no runtime, secrets, live data or deployments
  changed; moments publishing and search remain unimplemented.

### 2026-11-14: Full-screen avatar and cover viewing for self and peer profiles

- Added `FullScreenImageViewer` (`core/widgets/full_screen_image_viewer.dart`) supporting pinch-to-zoom (`InteractiveViewer`), safe URL handling via `avatarUri`, dark theme backdrop, close/back controls, and descriptive empty states.
- Enhanced `UserAvatar` and `UserCover` with optional `onTap` callbacks and accessibility semantics.
- Connected own profile in `HomeScreen` (profile tab) allowing users to tap and inspect their own avatar and cover image in full resolution, while preserving the avatar edit action button.
- Connected peer profile in `UsernameProfileScreen` allowing users to tap and view other users' avatars and cover photos in full screen.
- Enhanced `EditProfileScreen` to allow quick preview of avatar and cover images while editing profile.
- Automated verification: Added 9 widget tests in `test/view_profile_images_test.dart` covering both own and peer profiles, standalone viewer mechanics, invalid URLs, and descriptive feedback when images are unset. All 274 Flutter tests pass.

### 2026-11-14: Local avatar save configuration fix

- Diagnosed preview/save failure: service-local MEDIA_ENABLED was false and
  the Compose media-store container had not been created.
- Enabled local uploads, started media-store, provisioned the configured bucket
  with anonymous object reads only, ran pending migrations and restarted the
  UserService development watcher. Existing secrets were preserved.
- Forwarded Android emulator port 9000 alongside Gateway port 8080 for the
  configured loopback media URL. Forwarding needs reapplying after reconnect.
- Verification: 9/9 isolated PostgreSQL/S3/Gateway media tests passed; local
  bucket upload/public byte-identical read passed and anonymous listing was
  denied (403). Temporary verification object removed; no user photo changed.
- No mobile code/APK change required. Saving the selected photo in the running
  app remains a manual device check. Details: docs/specs/user/profile-media.md.

### 2026-11-12: Avatar and cover upload

- Recorded ADR-014 and `docs/specs/user/profile-media.md` before implementation;
  preserved existing dirty work. `.agents` rules/skills are absent locally.
- Added nullable cover_url and an object lifecycle ledger with a transactional
  retirement trigger. Raw authenticated own-account avatar/cover PUT/DELETE goes
  through Controller -> Service -> Repository/Storage. New accounts are projected
  before upload; administrator routes cannot change another account's images.
- JPEG/PNG/WebP magic/MIME/decode checks, 5/10 MiB limits, 40 MP / 12000 axis,
  animation rejection, ten-second decode deadline, bounded concurrency, rotation,
  resize/WebP and metadata removal protect uploads. Redis enforces 10/min/account.
  Approved HTTPS URL compatibility cannot attach managed objects or unsafe schemes.
  Old media deletion is durable, retried and follows profile commit; failed
  storage/transactions preserve the old reference. Name cooldown is unchanged.
- Added optional Compose media-store with digest-pinned SeaweedFS 4.53, loopback S3
  only and explicit credentials. MinIO pulls failed at both official registries;
  S3-compatible SeaweedFS was verified with real storage. Explicit bucket setup
  grants anonymous object reads, without anonymous listing/writing. No real .env,
  secrets, live project data or deployments were changed.
- Both Gateways forward bounded raw image bodies under existing /users routing
  with upload quotas and 60s deadlines. Normal body limits remain. Flutter adds
  library/camera selection, preview, upload/clear, progress/errors and generation
  fences, plus shared safe cover rendering on own/peer profiles. Independent media
  commits preserve unsaved name edits. Vault v1 adds optional cover URL metadata.
- Actual verification: shared/User/Nest builds PASS; User 125 unit PASS and clean
  type-aware lint; isolated real PostgreSQL/S3 E2E 87 PASS / 16 existing optional
  infrastructure SKIP (all 9 media cases PASS); Nest Gateway 23 PASS; Spring
  Gateway 20 PASS; Flutter format 75 files/0 changed, analyze clean, 265 tests PASS.
  Android debug APK, Compose config and diff whitespace checks PASS. Artifact/hash
  and repeatable commands are in the media spec.
- Production S3/CDN/TLS configuration, live migration, device camera/gallery and
  permission UX, lost-activity recovery and iOS build remain unverified. Uploads
  stay disabled until real media configuration is supplied and schema applied.

### 2026-11-11: Flutter wave 3 — supported account actions and honest readiness

- Dependency-ordered plan and source evidence were written before implementation
  in `docs/specs/user/mobile-wave-3.md`. Existing dirty work was preserved. No
  backend, secrets/.env, live data, Kafka or discovery policy changes in this wave;
  no new architectural decision/ADR is required for the supported client behavior.
- EditProfile combines display name/avatar URL validation, preview and clearing.
  Avatar-only PATCH omits name; combined updates respect the existing server-atomic
  30-day name policy. Phone remains read-only: Auth owns accounts.phone and User
  projects it, so profile phone edits can be overwritten. No upload claim is added.
- Password form follows the actual DTO plus known server policy (10–128 characters,
  common-password/prefix/email exclusions, no invented composition rule). Wrong
  current password stays a form error after session probing; unavailable probes,
  403, throttling and network errors are not presumed revocation. Retry-After is
  shown safely. Public account has no hasPassword/provider capability, so a Google
  login cannot establish password absence; first-password setup remains unsupported.
- Extended the existing coordinator for exclusive password/logout-all operations
  alongside single-flight refresh. Strict replacement pairs preserve current
  identity and retention consent, advance generation, invalidate old reads and
  replace authenticated navigation once. Home stops old work and drains known
  pending push registration before new Home. Late server writes after HTTP timeout
  still need a backend ordering contract; native push integration is unverified.
- Lost/malformed password responses never fabricate success or automatically retry
  the password mutation/old RT. Explicit reauthentication is offered. Acknowledged
  changes with persistence failure continue using the new in-memory session and
  warn honestly; other saved accounts are preserved. Storage failure cannot promise
  durable erasure. Logout-all requires confirmation/server acknowledgement, blocks
  repeat actions and reuses revocation teardown without retaining revoked sessions.
- Signup/OTP remains closed: AuthModule binds ConsoleOtpSender unconditionally and
  it performs no delivery in production. Real sender/verified delivery, generic
  enumeration-safe outcomes and structured throttling are prerequisites. Future
  UI must read verified:true, create no session from tokenless verification, then
  return to login. No OTP success or production readiness is claimed.
- Actual verification: baseline 202 tests rerun; final default 245 PASS, opt-in
  Debug 248 PASS, no failures/skips. Added 43 account-security/UI tests covering
  races, stale results, storage/push ordering, forms, confirmation and 360px/200%
  text with keyboard. Format check 71 files/0 changed, analyzer no issues; scoped
  diff whitespace check PASS. Android release built with dev flag true; AOT marker
  inspection passes across three ABIs. Artifact/hash are recorded in the wave-3
  spec. Existing local signing is not store signing. Android/iOS device UX, live
  Auth/push/secure-storage integration, OTP delivery and iOS build remain unverified.

### 2026-11-11: Flutter wave 2 — shared avatar, accessible theme and gated Debug

- Plan and detailed evidence: `docs/specs/user/mobile-wave-2.md`, recorded before
  implementation. Preserved the existing dirty worktree; no backend, secrets/.env,
  live data, Kafka or Smart Discovery policy changes. Wave 3 remains separate.
- Shared UserAvatar now handles all person-image API URLs with host/scheme checks,
  HTTPS in release, bounded decoding, no application auth headers and initials/icon
  fallback. SavedAccount/vault adds optional sanitized avatarUrl while reading old
  v1 rows. The edit badge opens an explicitly URL-only preview/editor through the
  existing avatarUrl PATCH contract; name cooldown/phone/upload are unchanged.
- Theme covers common surfaces/forms/buttons/chips/dialogs/SnackBars. Original
  coral stays as brand; dark coral with white reaches 5.74:1, secondary text on
  main background 5.74:1 and input hint text 4.80:1. Narrow/large-text layouts grow
  or wrap, including keyboard checks. Navigation/header/Debug were extracted from
  Home; internal HomeTab mapping preserves existing initialTab:2 behavior.
- Social labels are Vietnamese, search clears quickly, card bodies open profiles,
  embedded blocked chips are hidden while Settings initialTab:4 remains. Friends,
  mutuals and inbox dedupe within/across pages; single-card actions and unchanged
  returns retain pages/cursors/scroll. Server-hidden/unavailable mutual responses
  remove previous identities. Inbox shows local times and trimmed actor fallback
  from payload without profile-enrichment queries.
- Debug requires kDebugMode AND LOCCOC_DEV_TOOLS=true, independent of roles. Home
  and profile no longer show technical account/token data. Debug masks AT, never
  renders RT, bounds/redacts observational JWT claims and shares the coordinator
  for Force Refresh. Busy/stale-session guards protect reloads. Firebase setup,
  permission and server registration diagnostics are distinct; push disposal is
  idempotent and strict retained-logout detach remains intact.
- Actual checks: format 66 files/0 changed, analyzer no issues, default full suite
  202 PASS and opt-in development full suite 205 PASS (no skipped cases). Baseline
  was actually rerun: 171 PASS. Widget tests cover 360px/200% text/long names and
  keyboard. Final Android release with dev flag intentionally true built; AOT APK
  inspection found no Debug markers across three ABIs. Artifact/hash and repeatable
  verification command are recorded in the wave-2 spec.
- Native Android/iOS UI, live push/images/secure storage and iOS signing remain
  unverified. APK uses existing local signing, not store signing. Java native-access
  and firebase_core Kotlin migration advisories remain; no upgrade was attempted.

### 2026-11-11: Flutter wave 1 — correctness and shared session lifecycle

- Recorded the dependency-ordered plan before implementation in
  `docs/specs/user/mobile-wave-1.md`. Preserved preexisting uncommitted discovery,
  profile and backend work. The referenced `.agents` directory is absent locally.
- Own-profile Share now opens a real QR/link/copy/native-share sheet using the
  existing username/domain. Failed clipboard writes do not report success; Demo
  and invalid/missing usernames cannot fabricate public links.
- Real profiles use API avatars and friendCount, omit sample 128/24 statistics
  and biography, and label moments/feed/gallery as previews. Profile friends opens
  the retained tab, preserving loaded pages/cursors/subtab/scroll; returning from
  inbox or push-open refreshes both notification and friendship counts.
- Email login now matches LoginDto, classifies errors without message matching,
  safely displays Retry-After and removes Demo failure actions. Standalone Demo
  remains explicit without asserting real authentication/email verification.
- Extended the existing GoogleAuthService coordinator: single-flight rotation,
  generation-guarded requests/vault writes, no replay/retention of ambiguous RTs,
  coalesced revocation and one shared AuthScreen transition. Old read/refresh/logout
  results cannot overwrite a newer login, including the same account. Identity and
  other accounts' credentials are preserved. Push detach cannot trigger refresh.
- Backend change-password's ambiguous 401 is checked through GET /auth/sessions
  before rotation; wrong current password remains a form error. Ordinary 403,
  transport/timeouts/5xx and a second generic access 401 are nonterminal.
- Actual final verification: dart format check (53 files, 0 changed), flutter
  analyze (no issues), flutter test (171 passed, no failures/skips), scoped diff
  whitespace check PASS. Tests include 360px/200% text with keyboard. Formatting
  normalized a few existing Flutter files without changing their behavior.
- No backend, .env/secrets, live data, Kafka/Smart Discovery decisions or deployment
  changes in this wave. Native Android/iOS sharing, push, secure storage and device
  UX remain unverified; no APK/release/iOS build or release-debug exclusion claim.
  Wave 2/3 remain deferred; no new architectural/product approval is needed for
  the implemented wave 1 fallback. See the linked spec for evidence and limits.

### 2026-11-10: Smart friend discovery design preparation

- Recorded the supplied PostgreSQL + outbox/Kafka + Neo4j + Redis clarification
  verbatim in `docs/specs/user/smart-discovery-input-2026-11-10.txt`.
- Added ADR-012 and `docs/specs/user/smart-friend-discovery.md`: baseline decisions,
  repository gaps, privacy/cache consistency boundaries, proposed APIs, rollout
  sequence, verification checklist and Q1–Q10 awaiting product confirmation.
- Discovery accepts account-status projection lag and third-party ranking staleness
  until cache refresh; synchronous PostgreSQL block checks remain mandatory.
  Existing caller/target authority checks under ADR-006 remain unchanged.
- Documentation only: no runtime code/configuration, schema/data, services or
  secrets changed. This feature is not implemented; no runtime tests were run.

### 2026-11-13: Publish chat-service for review against main

- User reported satisfactory local testing and explicitly requested commit,
  remote push and a pull request into main. The branch also contains the AI
  implementation inherited from filter_service; main does not yet include it,
  and the AI-only PR9 is still open. The new PR must describe this overlap.
- Fresh pre-push verification: root Nest build passes; Flutter analyze is clean
  and all131 tests pass; Chat5 unit +27 PostgreSQL/HTTP/socket integration,
  gateway3 unit +26 e2e, AI60 unit +13 e2e all pass. Chat database validation
  uses a disposable PostgreSQL container; existing project data is untouched
  by these verification suites. All9 OpenAPI specs/83 operations pass schema,
  reference and concrete-route checks.
- Android debug APK was built and installed on both local emulators earlier.
  User manual testing is reported by the user; automated tests do not establish
  every manual checklist item. The known native iOS dependency conflict and
  unrelated Notification/MySQL/PayOS setup limits remain documented.
- Service env credentials, JWT/FCM files, local test-account passwords and build
  outputs are excluded. The pre-existing local Flutter analyzer exclusions remain
  outside this delivery commit.

### 2026-11-13: Two local chat test accounts

- At the user's request, created `chat.a@loccoc.test` / `chat_test_a` and
  `chat.b@loccoc.test` / `chat_test_b`, with local test phone fields
  `+84900000001` and `+84900000002`. Both accounts completed the normal
  development console OTP verification and password login through the gateway.
  Passwords were supplied only in the conversation, not written into the repo.
- Claimed usernames, sent/accepted their friend request through the actual User
  APIs, and verified the friendship from both accounts. Created an empty direct
  chat and confirmed the recipient can interact. No chat messages were seeded;
  verification sessions were logged out after setup.
- Current login API accepts email/password; the mobile label suggesting phone
  login does not establish backend phone-login support. Use email on each emulator.

### 2026-11-13: Two-emulator Android build collision

- Recovered the exact reported64s failure from Gradle daemon89382: task
  `:app:copyFlutterAssetsDebug` failed with `NoSuchFileException` for generated
  `flutter_assets/FontManifest.json`. Two Gradle daemons started builds in the
  same MobileApp/android checkout at20:59:06 and20:59:10; the other build produced
  an APK at21:00:14. Both emulators are ARM64, so the failure does not establish
  an emulator ABI incompatibility or a missing source font asset.
- Installed the successfully built APK onto emulator-5554 with `adb install -r`
  and launched MainActivity. Install returned Success; app PIDs were verified on
  both5554 and5556. Existing5556 Flutter run was preserved. No account login or
  two-account chat exchange was performed by this recovery.
- Updated the [runbook](docs/guides/chat-two-emulators.md) to build once and install
  the same APK on both emulators. If debugging with separate Flutter run sessions,
  wait until the first build/install completes before starting the second; avoid
  clean/cache deletion during builds. No Gradle tracking workaround or dependency
  upgrade is needed for this observed output collision.

### 2026-11-13: Local backend configuration audit

- Verified PostgreSQL5433, Redis6379 and Kafka9092 healthy. Existing project
  databases use `auth`, `user` and `chat`; service defaults `accounts`/`users`
  do not match this volume. Auth/User local env credentials were aligned with
  read-only verified credentials from the running PostgreSQL container; no role
  password rotation or volume removal. Their migration commands completed.
- Auth/User/Chat/Notification/Gateway internal tokens match; User/Notification
  public keys match Auth. Base URLs currently omit trailing slashes; a direct
  probe demonstrated `/internal/access`401 versus `//internal/access`404 with
  the clients' existing path concatenation. Running services need restart after
  env changes; Gateway health200 does not establish Auth availability.
- Built AI/Chat/Notification; smoke-started Auth, User, Chat, AI and Nest gateway
  on temporary ports55810–55814 and stopped only those test processes afterward.
  Auth/User/gateway returned expected401 for invalid/missing auth; AI/Chat health
  returned200. Chat DB contains its migration and conversation/message tables.
- Remaining local blockers: Notification role/database not provisioned; its env
  enables FCM but configured credential file is absent. Admin/Payment MySQL3307
  is not listening and current Compose does not supply MySQL; PayOS credentials
  are unset. Spring gateway runtime was not started (alternative default8080).
  No Gemini/PayOS/FCM provider calls or real payment/push delivery were performed.
  Setup notes added to the [OpenAPI/Bruno guide](docs/guides/services-openapi-bruno.md).

### 2026-11-13: OpenAPI catalog for all backend services

- Added standalone OpenAPI3.0.3 files for Auth, User, Notification, Admin,
  Payment, Nest gateway and Spring gateway. Existing AI/Chat specs remain the
  contracts for those services. The [catalog and Bruno guide](docs/guides/services-openapi-bruno.md)
  links all nine specs, default ports, auth setup and a real-account test flow.
- Specs follow implemented controller/DTO/service returns and guard behavior,
  including Auth internal-only routes, session rotation, social request IDs,
  notification cursors/devices, actual Java envelopes and webhook status handling.
  Gateway specs describe their owned health/probe operations and link downstream
  specs; import each downstream file to obtain its Bruno requests.
- Documented existing integration limits: both gateways default8080, Spring lacks
  AI/chat/notification routes; Java Admin/Payment trust numeric identity headers,
  while current Nest IAM injects UUIDs. No new JWT/RBAC compatibility guarantee
  or payment idempotency behavior was introduced. Java payment/admin databases
  remain separate; callback acknowledgement does not prove payment verification.
- Validation: all nine specs pass the official OpenAPI3.0 schema, internal refs,
  operation IDs, required path parameters and implemented concrete-route coverage.
  The seven new specs contain74 operations; including AI/Chat there are83.
  Input/response schema spot checks and documentation links pass. No business code,
  secrets, databases or external providers were changed/called; Bruno GUI import
  and live endpoint execution were not performed for this documentation task.

### 2026-11-13: Deliver authenticated realtime chat on local chat-service

- User approved the [chat design](docs/specs/chat/realtime-chat-design.md).
  Added Nest Chat Service on 8083 with its own PostgreSQL database/role and
  additive migration CLI. Auth/User authority from main authenticates every
  HTTP request and socket operation/delivery; only active friends can interact.
  Participant history remains readable after block/unfriend, while fresh profile
  exposure and new interactions fail closed.
- REST conversation/message/read operations route through the Nest gateway.
  Transactional sequences, monotonic read cursors and sender/client UUID
  idempotency persist across restarts; UUID case is normalized before locking.
  Socket.IO namespace `/chat` uses the direct service origin, emits after commit,
  rechecks receiving sessions and supports bounded typing. REST recovers missed
  events; no exactly-once transport or multiple-replica claim.
- Flutter adds inbox, friend chooser and conversation screens under the existing
  authenticated Home entry. Shared refresh, account disposal, uncertain-send retry,
  POST/socket merge, paged recovery and read receipts are covered. Socket policy
  denial preserves other history/drafts; queued inbox invalidations survive slow
  requests; typing transitions share a throttle. User-Service outages disable
  interaction while authenticated participant history still loads.
- Verification: Chat build, 5 unit + 27 integration tests (7 PostgreSQL,
  6 HTTP, 14 real Socket.IO); gateway build, 3 unit + 26 e2e; Auth 77 unit +
  25 HTTP passed (18 opt-in PostgreSQL cases skipped). Flutter analyze clean,
  full 131 tests passed, Android debug APK built. Database helper/migration CLI
  passed twice on a disposable database with the dedicated chat role; compiled
  service health200 and missing-auth401 verified. OpenAPI passes the official
  3.0 schema plus nullable conversation response checks; documentation links and
  shell syntax pass. Independent review findings were reproduced and fixed.
- [Runbook](docs/guides/chat-two-emulators.md), [service/API setup](chat-service/README.md),
  [Bruno OpenAPI](chat-service/openapi.yaml) and
  [chat verification guide](docs/specs/chat/realtime-chat-design.md#8-kiểm-thử-chấp-nhận) are ready.
  Two real accounts on two emulator UIs have **not** been exercised; automation
  uses real PostgreSQL/socket clients with IAM/profile fixtures. Native iOS build
  remains blocked by main's Firebase/AppCheck versus GoogleSignIn dependency
  conflict. The runbook therefore uses two Android AVDs.
- Foreground realtime requires the Tin nhắn flow open; returning Home disposes
  chat state/socket, and reopening loads history. No background push, app-wide
  chat badge, groups/media or distributed quotas. Existing analysis exclusions
  remain uncommitted; existing Flutter lock pins are preserved alongside new
  socket dependencies. No real secrets or project database volumes changed.
  This chat feature stays on the local branch; no new push/PR was requested.

### 2026-11-13: Prepare chat-service with real main authentication

- User selected real login integration from `main` on local `chat-service`.
  Main's Auth/User/Notification, Flutter session/refresh/friends and gateway
  account authority are retained. AI multipart streaming, cancellation and
  its rate limiter are integrated with the authenticated gateway rather than
  removing main's account access checks. Client identity/internal/forwarding
  headers are filtered before upstream calls.
- Main integration reconciles workspace/package/lockfile/config differences.
  Gateway/Auth/User keep main's per-service environment loading. AI still uses
  its existing root environment; direct AI access is unauthenticated while
  gateway access now requires a real Bearer token. AI OpenAPI/Bruno instructions
  document that distinction.
- Verified: common/gateway/auth/user/AI build; gateway 3 unit + 23 e2e,
  Auth 77 unit + 25 e2e, User 37 unit + 18 e2e, AI 60 unit + 13 e2e,
  Flutter analyze clean + 99 tests. Auth/User database integration suites
  skipped 48 cases because their opt-in database configuration was not enabled.
  Updated AI OpenAPI passes the official OpenAPI 3.0 schema.
- Chat itself is not implemented or approved yet. Proposed scope/design and
  implementation milestones: [chat design](docs/specs/chat/realtime-chat-design.md)
  and [ADR-012](docs/adr/ADR-012-realtime-chat.md). The
  [two-emulator guide](docs/guides/chat-two-emulators.md) distinguishes current
  login setup from future chat commands/checks. Design review precedes feature code.
- Two original local Flutter edits (analysis exclusions and four SDK-related
  transitive lockfile updates) remain outside the integration commit. A named
  stash `chat-service: preserve local Flutter changes before main integration`
  retains their pre-merge form as a backup. No local secrets or database volumes
  were changed. No live two-device login/chat was performed.

### 2026-11-04: Merge custom/identity into main

- Merge source: local custom/identity at 425d157, including its rate-limit update.
  Auth/User/Notification behavior, migrations and tests follow custom/identity.
  Compatible explicit Auth/User migration commands and the Spring gateway
  alternative from main are retained.
- Resolved package.json by retaining both migration commands and the notification
  startup command. Combined both branches' context documentation. The root build
  now selects services explicitly because the previous directory glob selected
  none with the installed Windows/pnpm setup.
- Verification: shared library and all four Nest services build; User/Notification
  lint passes. Auth: 77 unit + 43 HTTP/PostgreSQL tests; User: 37 unit + 48
  HTTP/PostgreSQL/Kafka tests; Notification: 27 tests including PostgreSQL/Kafka;
  Nest gateway: 16 tests; Spring gateway: 19 tests; Flutter: 99 tests. All passed.
- PostgreSQL integration checks used a disposable container on port 55439, and
  Kafka checks used generated test topics with cleanup. Production data and
  local secrets were not modified. The Spring alternative retains its existing
  five prefixes; notification routing is available through the Nest gateway.

### 2026-11-03: Social outbox batching and independent cleanup

- SocialOutboxPublisher now sends up to 20 selected events in one Kafka send,
  then marks their IDs published with one SQL update. Empty batches do not send.
- Publishing still holds the existing PostgreSQL transaction/row locks across
  Kafka I/O; at-least-once delivery, stable event IDs and consumer deduplication
  are unchanged. Send/DB failures leave the transaction retryable.
- Cleanup has its own five-minute timer and removes up to 500 published rows
  older than seven days per run. Cleanup failures are isolated from publishing;
  overlapping cleanup is guarded and scheduled work is awaited on shutdown.
- Verification: UserService build/lint passed; 35 unit tests and 5 integration
  tests passed. PostgreSQL 17 was disposable; Kafka was mocked. No project
  database, secrets or deployment configuration was changed.
- Details: docs/specs/user/social-outbox-publisher.md and ADR-007.

> Notification implementation (2026-10-30): added notification-service (8084),
> signed cursor inbox, monotonic per-user lastSeen, per-item readAt, counts,
> social transactional outbox/Kafka, durable FCM push jobs and Flutter inbox/push.
> See [ADR-007](docs/adr/ADR-007-notifications.md),
> [setup/learning](docs/specs/notification/setup-and-learning.md) and quest.txt §6.8.
> Verified with disposable PostgreSQL/isolated Kafka topics and mocked FCM; real
> Firebase/APNs credentials/native signing and project database migrations remain
> deployment steps. No real .env or project databases were changed. Account-deletion
> anonymization policy remains open. Inbox TTL 90 days; push delivery window 24h.
> `npm run dev` in notification-service builds once and starts the server without watch mode.

> **Tài liệu lưu trữ toàn bộ ngữ cảnh phát triển (Context Snapshot)** dùng để nạp vào các phiên làm việc (Conversation) mới của AI Assistant hoặc bàn giao giữa các developer.

---

## Cập nhật 2026-10-21: NestJS shared guard dependency resolution

- Fixed `npm run start:user` failing to inject `Reflector` into `JwtAuthGuard`: the service and `libs/common` loaded distinct instances of `@nestjs/core` under pnpm peer contexts.
- `@loccoc/common` declares Nest common/config/core as peer dependencies; all three Nest services inject the workspace package through `dependenciesMeta`. Workspace builds synchronize injected dependencies.
- Regression check: `npm --prefix user-service run test:guards` verifies actual compiled guard injection with Node package resolution, without database access or environment secrets.
- Verified: user-service build, 3 unit tests, guard smoke test, and startup with PostgreSQL (`Nest application successfully started`). Existing peer-range warnings for Nest 12 integrations remain a separate compatibility concern.

## Cập nhật 2026-10-21: LocCoc mobile camera home

- Added a coral/cream camera-first home screen with black pill navigation, photo review/retake and local session memories. No photo upload or friend delivery is implemented.
- Camera plugin uses photo-only access (`enableAudio: false`), Android CAMERA and iOS usage description; lifecycle and route visibility control camera ownership.
- Login behavior is unchanged. Preview with `flutter run --dart-define=PREVIEW_HOME=true`; `/home` is reserved for future successful-login navigation.
- Architecture and scope: `docs/adr/ADR-006-mobile-camera-home.md`, `docs/specs/mobile-home.md`. Run `flutter analyze` and `flutter test` in `MobileApp`.
- Verification: analyzer clean, 2 existing login tests and 4 home tests pass; home rendering inspected. Android debug APK builds with PREVIEW_HOME enabled. Kotlin incremental compilation is disabled for the Windows cross-drive Pub cache layout.

## 1. Tổng Quan Kiến Trúc Dự Án (Monorepo Layout)

* **Repository:** `LocCoc IAM & Subscription Platform`
* **Cấu trúc Monorepo:**
  * `api-gateway` (NestJS 12, Port: `8080`): Edge proxy, Helmet, CORS, Rate Limit, Forwarding `x-request-id`.
  * `auth-service` (NestJS 12, Port: `8000`): Quản lý danh tính, JWT (RSA/EC keys).
  * `user-service` (NestJS 12, Port: `8081`): Quản lý profile người dùng.
  * `admin-service` (Spring Boot 3 / Java 17, Port: `8086`): Quản trị Tiers, Override gói cước, Audit Logging, Dashboard Reports & Analytics, System Moderation & Reports.
  * `payment-service` (Spring Boot 3 / PayOS SDK 2.x, Port: `8085`): Tạo link VietQR PayOS, tiếp nhận Webhook HMAC SHA256, kích hoạt gói Subscription, Auto-expiration.
  * `libs/common`: Thư viện dùng chung của NestJS (Guards, Decorators, Filters).
  * `MobileApp`: Ứng dụng di động Flutter (iOS & Android).

---

## 2. Hạ Tầng & Cơ Sở Dữ Liệu (Docker Compose)

Khởi động qua: `docker compose up -d`
* **MySQL 8.0 (Port `3307`):** Dành riêng cho `admin-service` và `payment-service`.
  * `admin_db` (`admin_user` / `admin_password`): Bảng `audit_logs`, `tiers`, `user_subscriptions`, `system_reports`.
  * `payment_db` (`payment_user` / `payment_password`): Bảng `tiers`, `payment_transactions`, `user_subscriptions`.
  * Khởi tạo tự động qua script: [docker/mysql/init-databases.sql](file:///c:/HDV/LocCoc/docker/mysql/init-databases.sql)
* **PostgreSQL 17 (Port `5433`):** Dành cho `auth-service` và `user-service`.
* **Redis 7 (Port `6379`):** Caching Tier (`user:{userId}:tier`) và Rate Limiting.
* **Kafka 4.3.1 (Port `9092`) + Kafbat UI (Port `9080`):** Xử lý sự kiện bất đồng bộ:
  * Topic `subscription.events`: Phát khi user được kích hoạt / gia hạn / override gói.
  * Topic `payment.events`: Phát khi đơn thanh toán hoàn tất.
  * Topic `admin.moderation.events`: Phát khi Admin duyệt xử lý báo cáo vi phạm (BAN_USER, DELETE_POST, etc.).

---

## 3. Tích Hợp Cổng Thanh Toán PayOS (SDK 2.x)

* **SDK Version:** `vn.payos:payos-java:2.0.1`
* **Thông tin kênh:** Kênh `LocCoc` - Ngân hàng `MBBank` (`0867674359` - `NGUYEN DUC THINH`).
* **Cấu hình môi trường (`.env`):**
  ```env
  PAYOS_CLIENT_ID=b5673b46-cebc-4f4e-8d13-7d4f4ce9bc7a
  PAYOS_API_KEY=<api-key-tu-dashboard>
  PAYOS_CHECKSUM_KEY=<checksum-key-tu-dashboard>
  PAYOS_RETURN_URL=http://localhost:8080/payments/success
  PAYOS_CANCEL_URL=http://localhost:8080/payments/cancel
  ```
* **Công cụ Tunnel Public Webhook:**
  * Dùng **Cloudflare Tunnel**: `cloudflared tunnel --url http://localhost:8085` (tránh trang cảnh báo của ngrok free).
  * Webhook URL đăng ký: `https://<tunnel-url>/payments/webhook/payos`
* **Scripts Đăng Ký Webhook Đã Tạo:**
  * PowerShell: `.\scripts\register-webhook.ps1 -WebhookUrl "<URL>"`
  * Node / npm: `npm run webhook:register <URL>`

---

## 4. Các API Đã Triển Khai & Kiểm Thử Thành Công (Postman Ready)

| Service | Method | Endpoint | Mô tả & Header |
| :--- | :--- | :--- | :--- |
| **Payment** | `POST` | `/payments/create-checkout` | Tạo link VietQR PayOS (`Header: x-user-id: 1`, `Body: {"tierId": 2}`) |
| **Payment** | `POST` | `/payments/webhook/payos` | Nhận Webhook từ PayOS (Verify HMAC SHA256 & Idempotency) |
| **Payment** | `POST` | `/payments/webhook/confirm` | API đăng ký Webhook URL với PayOS |
| **Payment** | `GET` | `/subscriptions/me` | Lấy gói đang hoạt động của User (Kèm auto-expiration check) |
| **Payment** | `GET` | `/subscriptions/history` | Lịch sử mua gói của User |
| **Payment** | `GET` | `/health` hoặc `/` | Health check endpoint |
| **Admin** | `GET` | `/admin/tiers` | Lấy danh sách các gói cước (`FREE`, `PRO`, `VIP`) |
| **Admin** | `POST` | `/admin/tiers` | Tạo gói cước mới (`ENTERPRISE`) |
| **Admin** | `PUT` | `/admin/tiers/{id}` | Cập nhật thông tin / giá / hạn mức gói |
| **Admin** | `POST` | `/admin/users/{userId}/override-tier` | Nâng/Gán Tier thủ công (`Body: {"tierId": 3, "durationDays": 30, "reason": "..."}`) |
| **Admin** | `GET` | `/admin/audit-logs` | Xem nhật ký kiểm toán thao tác của Admin |
| **Admin** | `GET` | `/admin/reports/overview` | Báo cáo Dashboard tổng quan (Tổng user, doanh thu, gói) |
| **Admin** | `GET` | `/admin/reports/tiers-distribution` | Thống kê tỷ lệ phân bổ người dùng theo gói |
| **Admin** | `GET` | `/admin/reports` | Xem danh sách các báo cáo vi phạm (POST, USER, CHAT) |
| **Admin** | `POST` | `/admin/reports` | Tạo báo cáo vi phạm mới |
| **Admin** | `PUT` | `/admin/reports/{id}/resolve` | Admin duyệt xử lý vi phạm & phát Kafka event |

---

## 5. Các Vấn Đề Kỹ Thuật Đã Xử Lý (Key Gotchas & Solutions)

1. **Spring Boot .env Loading:**
   * *Vấn đề:* Khi chạy `mvn spring-boot:run` từ thư mục con, Spring Boot không tự động đọc file `.env` ở thư mục gốc.
   * *Giải pháp:* Đã bổ sung hàm `loadDotEnv()` thuần Java trong [PaymentServiceApplication.java](file:///c:/HDV/LocCoc/payment-service/src/main/java/com/loccoc/payment/PaymentServiceApplication.java) và [AdminServiceApplication.java](file:///c:/HDV/LocCoc/admin-service/src/main/java/com/loccoc/admin/AdminServiceApplication.java) để nạp biến môi trường vào `System.setProperty()` trước khi Spring khởi động.
2. **PayOS Test Ping Webhook 400 Error:**
   * *Vấn đề:* Khi bấm xác nhận Webhook trên PayOS, PayOS gửi 1 request test (chưa có đơn hàng trong DB), code cũ ném ngoại lệ 400 khiến PayOS báo `Webhook url invalid`.
   * *Giải pháp:* Trong [SubscriptionService.java](file:///c:/HDV/LocCoc/payment-service/src/main/java/com/loccoc/payment/service/SubscriptionService.java), nếu `orderCode` không có trong DB thì ghi log và return thành công, đồng thời `PayOSWebhookController` luôn phản hồi `HTTP 200 OK`.
3. **Ngrok Interstitial Warning Bypass:**
   * *Vấn đề:* Ngrok Free trả về trang HTML cảnh báo người dùng làm chặn request JSON của PayOS.
   * *Giải pháp:* Chuyển sang sử dụng **Cloudflare Tunnel (`cloudflared`)** hoàn toàn miễn phí và không bị chặn.
4. **Mã Hóa Tiếng Việt UTF-8 (Unicode):**
   * *Vấn đề:* Tên gói tiếng Việt có dấu bị lỗi font khi query qua API.
   * *Giải pháp:* Bổ sung `useUnicode=true&characterEncoding=UTF-8` vào chuỗi kết nối MySQL JDBC trong `application.yml` và đảm bảo database dùng `utf8mb4`.
5. **DTO Field Validation (`durationDays`):**
   * *Vấn đề:* Request can thiệp gói `/admin/users/{userId}/override-tier` yêu cầu trường `durationDays` (số ngày muốn gia hạn/cấp gói).
   * *Giải pháp:* Body chuẩn: `{"tierId": 3, "durationDays": 30, "reason": "..."}`.

---

## 6. Lệnh Vận Hành Nhanh (Cheat Sheet)

```powershell
# 1. Bật toàn bộ database & message broker
docker compose up -d

# 2. Bật tunnel ra internet cho Webhook
cloudflared tunnel --url http://localhost:8085

# 3. Chạy Payment Service (Port 8085)
npm run start:payment

# 4. Chạy Admin Service (Port 8086)
npm run start:admin

# 5. Đăng ký Webhook PayOS
npm run webhook:register https://<your-tunnel-url>/payments/webhook/payos
```

## Post service (2026-10-21)

Spring post-service (8087) provides POST /posts for existing media metadata and DELETE /posts/{id}?ownerId=UUID for idempotent soft deletion. Controller/DTO -> transactional service -> JPA repository; own database with persistent local H2 and optional PostgreSQL. Both gateways route /posts via POST_SERVICE_URL. No JWT yet: client ownerId is development-only and must become authenticated principal identity before public deployment. No uploads, recipients or feed fan-out yet. See post-service/README.md, docs/specs/post-service.md and ADR-007.

Verification: post-service Maven tests 6/6 passed with H2; Spring gateway tests 20/20 passed with loopback upstream and mocked Redis; Nest gateway build passed and new post proxy tests 2/2 passed. PostgreSQL deployment and a live mobile upload flow have not been tested.

## Spring MVC Gateway Alternative

`api-gateway-spring` implements the same five route prefixes as the Nest gateway on port 8080, using Controller -> Service -> Repository, Redis atomic IP quotas, CORS, request IDs and standard gateway errors. No business database, automatic retries or redirects. Configuration and startup: `api-gateway-spring/README.md`. Stop Nest gateway before starting the Spring alternative. Spec: `docs/specs/gateway/spring-mvc-gateway.md`; decision: ADR-005. Verification uses a loopback HTTP upstream and mocked quota repository; real-service/Redis deployment smoke tests remain environment-dependent.


## PostgreSQL first-run migrations

Docker creates databases/roles only. The shared environment validator defaults TYPEORM_MIGRATIONS_RUN=false, which overrides the database factory fallback. Use npm run db:migrate:auth and npm run db:migrate:user to apply pending migrations explicitly; synchronize remains false. Postman OTP verification requires Register first and a fresh development OTP. Both gateway implementations route the same service prefixes, with documented differences in quotas, proxy trust, security headers and health probes.

Bootstrap verification (2026-10-19): applied all three auth migrations and the users migration to local Compose PostgreSQL, confirmed the tables and re-ran both migration runners successfully. Live Spring gateway /health returned 200; /auth/verify-otp with a nonexistent diagnostic email and invalid OTP returned 200 with verified=false. Auth unit tests: 28 passed. User migration configuration: 2 passed; existing AppModule test fails resolving JwtAuthGuard Reflector. No secrets or PostgreSQL volumes were changed.


## Spring gateway error envelope (WebAppBusTicket pattern)

api-gateway-spring uses ErrorCode + AppException + GlobalExceptionHandler and ApiResponse(code,message,result). Both gateway failures and upstream HTTP 4xx/5xx errors are normalized; messages are catalog-based to avoid exposing SQL/secrets. HTTP status, auth/retry headers and x-request-id remain available. Successful upstream bodies are unchanged, including verified=false on HTTP 200. Direct service responses and Nest gateway are unchanged. This supersedes the earlier transparent-error contract for Spring gateway.

Post-service exceptions now use the Spring gateway AppException/ErrorCode/ApiResponse contract, including framework errors and validation; success responses remain unchanged.

Mobile login now calls POST /auth/login using core/constants/api_constants.dart (Android emulator gateway 10.0.2.2:8080; API_BASE_URL override for phone). Success requires authenticated=true and both tokens; tokens remain in memory. Android debug allows HTTP. Refresh and persistent sessions remain pending.

Mobile API layer now includes all existing Auth endpoints and Post create/delete, centralized endpoint constants, shared HTTP errors/timeouts, explicit refresh coalescing and token rotation. UI beyond login is not connected yet; media upload is still absent from backend.
## 7. IAM Social Login (2026-10-23)

- `auth-service` implements `POST /auth/social/google` and `POST /auth/social/apple`, public through the existing gateway `/auth/*` route; rate limit: 5 requests/IP/minute/provider.
- Provider ID tokens are verified with `jose` and fixed Google/Apple JWKS: RS256 signature, issuer, configured audience/authorized party, expiry, issuance time and nonce if present. Redis consumes the signed-token digest atomically to reject replay.
- `identities` belongs to the accounts PostgreSQL database, keyed by `(provider, provider_user_id)` and linked to `accounts.id`. Auto-link requires a signed verified email and an active local account. Pending accounts require additional verification to prevent account pre-hijacking; suspended/deleted accounts cannot sign in.
- Apple private relay emails are retained. Optional Apple `name` is untrusted display metadata, saved on first identity creation only; it is never used for authentication or linking. Subsequent sign-ins can omit email/name for an existing identity.
- Social-only accounts have a nullable password hash. Social sessions reuse `AuthService.createSession` and `TokenService`; normal refresh-token rotation, replay detection and logout apply.
- Deployment: set `GOOGLE_CLIENT_IDS` and `APPLE_CLIENT_IDS`, then run migration `CreateIdentities1710000001200` via the auth deployment's `TYPEORM_MIGRATIONS_RUN=true`. Local `.env` and real databases were not changed for this implementation.
- Tests use locally signed mock ID tokens and provider JWKS fixtures, covering wrong audience/issuer, expiry, signature, nonce, account linking, relay/name persistence, rate limits, gateway routing and session compatibility. See [spec](docs/specs/auth/social-login.md) and [ADR](docs/adr/ADR-005-social-login.md).

## 8. Mobile Google login fixes (2026-10-26)

- Google SDK initialization now propagates failures and only marks initialization complete after success, allowing a later retry.
- Mobile logout calls the existing gateway `POST /auth/logout` with the LocCoc access token before clearing the in-memory session and signing out Google. An expired AT is refreshed through `POST /auth/refresh`; rotated credentials are retained for a failed logout retry. If both AT and RT are rejected, local logout can complete.
- While logout is pending, duplicate submissions are disabled. Network/server errors retain the current screen with a retry message; completed logout removes authenticated routes. No persistent mobile token store currently exists.
- Verification: all 18 Flutter tests passed, including initialization retry, authenticated logout ordering, expired AT/refresh rotation, rejected credentials, network failure and logout UI retry. Provider and HTTP responses are mocked; live Google login was not exercised.

## 9. Android startup/build fix (2026-10-26)

- Reproduced `:google_sign_in_android:compileDebugKotlin` failure: Kotlin incremental cache conversion failed because plugin sources are in the Pub cache on C: while the Android project is on D: (`this and base files have different roots`).
- Set `kotlin.incremental=false` in `MobileApp/android/gradle.properties`; documented the compile-time tradeoff in the mobile README. No authentication code changes were needed.
- Verified debug APK build and `flutter run --debug --no-pub --no-resident` on the connected M2103K19G (Android 13). The app process remained running and its checked error log contained no Flutter/AndroidRuntime crash. Flutter analysis reported no issues and all 18 tests passed. Google account sign-in was not exercised.

## 10. Android Google server client ID fix (2026-10-26)

- The mobile adapter previously passed null for `serverClientId` and Android had no Google Services configuration, causing `serverClientId must be provided on Android` before account selection. The adapter now reads the public `GOOGLE_SERVER_CLIENT_ID` Dart build define, while preserving explicit overrides and native configuration fallback.
- `scripts/run-mobile.ps1` forwards only public mobile configuration from root `.env`. It uses an explicit Web client ID, or the existing single `GOOGLE_CLIENT_IDS` entry; multiple backend IDs require selecting the web client explicitly. The local `.env` and backend token verification were not changed.
- SDK configuration failures now display a readable Vietnamese message. Tests verify forwarding the build define, explicit override and configuration failure without backend calls.
- Verification: Flutter analysis passed; all 21 Flutter tests passed with a test Web client ID; launcher checks passed for existing configuration, public-only arguments, explicit overrides and invalid ID rejection. Built, installed and launched the debug APK on `emulator-5554` using the current local Google ID. Live account sign-in and Google Cloud package/SHA-1 registration still require verification.

## 11. Keep Google configuration in ordinary Android builds (2026-10-26)

- Follow-up failure: the app was installed again at 20:16 after the launcher build at 20:15. The newer compiled Flutter kernel did not contain the configured Google client ID; the launcher-only fix was lost during an ordinary rebuild. In the installed Android plugin, `clientConfigurationError` specifically maps to a missing server client ID.
- Android Gradle now resolves the public Web client ID from the process environment or root `.env` and generates `default_web_client_id`, which the Google SDK uses when no Dart override is supplied. Enabled AGP 9's `resValues` build feature. No backend secrets are included as assets and the local `.env` is unchanged.
- Verified an Android debug build without Google Dart defines, checked that the generated resource and packaged APK contain the exact locally configured public ID, and passed all 21 Flutter tests without Google build defines. Installed and launched using ordinary `flutter run` on `emulator-5554`; Android resource lookup confirmed the installed app resolves the expected Google ID. Live Google account authentication remains a separate check.

## 12. Local Web OAuth client configuration (2026-10-26)

- Google Play services logged `You must use a Web client as the server client ID` after account selection. The previous single allowed ID was an Android client ID, so it was incorrectly reused as `serverClientId` by the native fallback.
- The user supplied a Web application OAuth client ID from the same Google Cloud project. The ignored root `.env` now sets it explicitly as `GOOGLE_SERVER_CLIENT_ID` and includes both the new Web ID and the existing Android ID in `GOOGLE_CLIENT_IDS`. No client secret or tracked credential was added.
- Rebuilt and reinstalled the app on `emulator-5554`; Android resource lookup confirms the installed app uses the supplied Web ID. Restarted the local auth-service so its audience allowlist reloads. Gateway health returns 200 and a deliberately invalid social token receives 401 through the gateway, confirming the social route and configured provider are reachable. A real Google account sign-in still needs to be tried by the user; Android OAuth registration for package `com.example.mobile_app` and the debug signing SHA-1 remains a Google Cloud check.

## 13. Google login replay after UI rebuild (2026-10-26)

- Confirmed the reported account remains active, is not deleted, and retains its Google identity. Safe auth diagnostics from the user's retry confirmed `token_replay`: Google returned a previously consumed ID token after the mobile rebuild. The old client mapped every 401 to a message suggesting the account was locked.
- Android now uses an independent Google platform adapter per interactive attempt with a cryptographically random 32-byte nonce. The same locally generated nonce is sent to the existing gateway exchange and checked by the backend. This avoids repeatedly initializing the high-level Google singleton and keeps backend replay protection intact. No account state, secrets, or replay markers were changed.
- Replay returns HTTP 401 with `SOCIAL_TOKEN_REPLAY`, logs only provider/event/reason, and displays a specific retry message. Other 401 responses use a neutral verification failure message.
- Verification: Flutter analysis passed; all 24 Flutter tests passed, including repeat login with distinct nonce-bound tokens, cancellation/retry, nonce forwarding, logout and error messages. All 48 focused backend unit tests and 15 social HTTP tests passed, including repeat login for the same subject with fresh nonces and rejection of reused tokens. Auth build and Android debug APK build passed.
- Installed and opened the corrected APK on `emulator-5554`. The user confirmed successful live Google sign-in with the reported account after installation.

## 14. Mobile Home Page Display & Form Login Integration (2026-10-27)

- **Vấn đề đã xử lý:** Trước đó sau khi đăng nhập (Google Sign-In hoặc Email/Password), màn hình hiển thị chỉ là màn debug thông tin token kỹ thuật thô (`Thông tin tài khoản`, `Access Token`) mà không hiển thị **Trang chủ (Home Page)** của LocCoc. Đồng thời form email/mật khẩu bị chặn với thông báo "Đăng nhập chưa khả dụng".
- **Hiện thực hóa Trang chủ chuẩn thiết kế (Home & Profile):**
  - Đã tích hợp đầy đủ bộ tài nguyên hình ảnh (`assets/images/`) theo bản vẽ thiết kế (`docs/design/Home.html`, `docs/design/Profile.html`, `docs/design/Home.png`, `docs/design/Profile.png`).
  - Triển khai toàn diện giao diện `HomeScreen`:
    - **Tab 0 - Trang chủ:** Header thương hiệu `LocCoc ✦`, lời chào `Chào, [Tên]` & avatar; Tiêu đề *"Một chút hôm nay. Những điều nhỏ xíu, gửi người thân yêu."*; Hàng Story bạn bè (*Mời bạn*, *Nam*, *Thảo Vy*, *Linh*, *Bân*); Bài đăng nổi bật (*Ảnh cà phê, Author pill, Huy hiệu Bạn thân, Nút tim tương tác*); Nút hành động nổi bật gradient *"Gửi một khoảnh khắc"*; Thanh điều hướng dưới 3 tab (*Trang chủ*, *Kỷ niệm*, *Cá nhân*).
    - **Tab 1 - Kỷ niệm:** Bộ sưu tập kỷ niệm với hình ảnh, nhãn thời gian và mô tả.
    - **Tab 2 - Cá nhân:** Hồ sơ người dùng hoàn chỉnh với chỉ số tương tác (128 Khoảnh khắc, 8 Bạn thân, 24 Ngày bên nhau), nút Chỉnh sửa hồ sơ, Góc kỷ niệm, Vòng tròn bạn thân, Cài đặt & Quyền riêng tư, Thông tin phiên đăng nhập & Nút Đăng xuất.
  - Kết nối `AuthApiClient.loginWithPassword` với endpoint `POST /auth/login`, đồng thời hỗ trợ chế độ Trải nghiệm nhanh (Demo) khi máy chủ backend đang ngoại tuyến.
- **Kiểm thử & Xác thực:** Toàn bộ 26 bài test Flutter (`google_auth_test.dart` và `widget_test.dart`) đều pass 100%; `flutter analyze` đạt 0 lỗi, bundle build thành công.

## 15. Service-local environment configuration (2026-10-27)

- `api-gateway`, `auth-service`, and `user-service` now load `.env` only from their own service directory, regardless of the shell's working directory. The root `.env` remains available for Docker Compose and other existing tooling, but is no longer a fallback for these three services.
- Shared Joi field definitions remain in `libs/common`, with separate gateway, auth, and user validators. Auth validates its own database and signing key; user validates its own database and verification key; gateway validates its routing, Redis, CORS, and rate-limit settings. Relative JWT key paths resolve from the service directory.
- Each service has a tracked `.env.example` and an ignored local `.env` populated from the existing root configuration. The existing root `.env` was left unchanged. Built all three services and `libs/common`; all three local configurations passed validation.

## 16. Physical Android Google login connection fix (2026-10-27)

- Found that every Android build defaulted to the emulator-only gateway host
  `10.0.2.2:8080`. Google and password login HTTP requests had no deadline, so
  an unreachable gateway could leave the login spinner running indefinitely.
  The connected M2103K19G had no API reverse forwarding; the host gateway was
  healthy on port 8080.
- Native mobile development now defaults to `127.0.0.1:8080`. Android debug
  builds run `configureDebugApiReverse` before `preDebugBuild`, forwarding port
  8080 for connected authorized devices and emulators even with cached builds.
  Explicit API URL overrides and the Web localhost default are preserved.
  INTERNET is declared in the main manifest, with local cleartext HTTP enabled
  only in debug. Deployment still requires an explicit HTTPS endpoint.
- Login exchanges have a 15-second deadline covering the response body. Timeout
  returns a readable Vietnamese error and releases the loading state. Late
  responses cannot complete a timed-out login; retry requests fresh Google
  credentials. Duplicate Google/password submissions are blocked. Backend
  verification, nonce/replay protection and local secrets are unchanged.
- Verification: 31 Flutter tests passed, including stalled network/header/body,
  timeout/retry, late success and duplicate Google taps. Flutter analysis passed;
  the debug APK built and ordinary `flutter run --debug --no-pub --no-resident`
  installed/launched it on M2103K19G. A direct request from the phone over the
  forwarded port received gateway HTTP 200 with `{"status":"ok"}`. App startup
  logs contained no Flutter/AndroidRuntime errors. Live Google account selection
  and successful provider login still need user confirmation.

## 17. Mobile Wi-Fi access after unplugging USB (2026-10-28)

- User confirmed Google login works with USB/loopback. Direct requests from the
  phone (`10.251.36.96`) to the laptop (`10.251.37.35:8080`) timed out even though
  the gateway listened on all interfaces and responded locally. Windows Wi-Fi
  was Public; an enabled local TCP firewall rule explicitly blocked
  `D:\MySystemApplication\node.exe` on that profile.
- After explicit user approval for a persistent, narrowly scoped exception,
  kept the existing Node Public TCP block on ports 1-8079 and 8081-65535. Added
  `LocCoc-Dev-Gateway-Phone-WiFi` to allow TCP/8080 only from that phone IP to the
  laptop IP on Wi-Fi, plus `LocCoc-Dev-Gateway-Block-Other-Devices` to retain
  explicit blocking on that port for other IPv4 peers and ordinary IPv6 unicast
  scopes. Domain, Private and Public firewall profiles all remain enabled.
- Removed ADB reverse forwarding and verified a direct request from the phone
  to the laptop LAN IP received HTTP 200 with `{"status":"ok"}`. This verifies
  the API connection uses Wi-Fi and does not depend on USB port forwarding.
  DHCP IP changes require updating the scoped exception and/or mobile API URL.
  No backend verification, authentication logic, or secrets were changed.
- Rebuilt, installed and launched the Android debug app on M2103K19G with
  `API_BASE_URL=http://10.251.37.35:8080`. Removed port 8080 ADB reverse again
  after the debug build so the installed LAN configuration does not depend on it.

## 18. Allow local Wi-Fi clients without fixed phone IPs (2026-10-28)

- At the user's explicit request, replaced the phone-IP allow rule and its
  companion other-device block rule with `LocCoc-Dev-Gateway-LAN-WiFi`.
  This allows inbound TCP/8080 for `D:\MySystemApplication\node.exe` from
  `LocalSubnet`, on Wi-Fi only, with Public/Private profiles and local address
  Any. No phone IP or laptop IP is fixed in the new firewall rule.
- Kept the existing Node Public TCP block on other ports and confirmed the
  effective default inbound policy is Block. All firewall profiles remain
  enabled. The previous phone-specific rules were removed after the Wi-Fi
  health check passed; their prior state is backed up locally for rollback.
- Verified a direct request from the connected Android phone to
  `10.251.37.35:8080/health` returned HTTP 200 with `{"status":"ok"}`.
  The installed app already uses this laptop LAN URL, so no rebuild is needed.
  Changing the phone's DHCP IP no longer requires a firewall update. A change
  to the laptop IP still requires updating the app's API URL.

## 19. Gateway routing after service-local environment split (2026-10-28)

- Gateway now validates `ADMIN_SERVICE_URL` and `PAYMENT_SERVICE_URL` with local
  defaults `http://127.0.0.1:8086` and `http://127.0.0.1:8085`. Existing gateway
  `.env` files without these keys can route to the standard local service ports.
  Explicit HTTP(S) URLs override the defaults; invalid values fail validation.
- Added the two URLs to `api-gateway/.env.example` and documented the existing
  `/admin/*`, `/payments/*` and `/subscriptions/*` routes. Custom URLs previously
  configured only in root `.env` must be supplied to Gateway's own environment.
- Admin/Payment source, environment loading, database and PayOS configuration
  are unchanged. Their existing loaders still use the root `.env`; keep those
  settings there. No actual `.env` files or secrets were modified for this fix.
- Verification: common library and Gateway builds passed. Twelve focused
  gateway tests passed, covering business routing with defaults/overrides,
  invalid URLs, unavailable Payment returning 502, and existing social routing.
  Upstreams were mocked; live Java services were not started for these tests.

## 20. User profiles, friendship and authoritative account access (2026-10-28)

- UserService renames full_name to display_name without data loss and adds a
  lowercase unique username (ASCII a-z, 0-9, underscore; 2–30 chars). NULL means
  onboarding is incomplete. Conditional assignment and a database trigger enforce
  one-time selection, including concurrent claims; deleted names stay reserved.
- Separate friend_requests, friendships and directional user_blocks tables enforce
  self/pair constraints and unique PENDING requests across both directions.
  SERIALIZABLE transactions with bounded retries cover send, accept/reject/cancel,
  unfriend, block/unblock. Blocking removes friendship and cancels pending requests;
  unblocking restores nothing. Terminal requests use resolved_at. Pair advisory
  locks, additional audit fields and spam/cooldown/idempotency policy remain in quest.txt.
- AuthService owns account state and exposes machine-authenticated internal access,
  snapshot and deletion endpoints. Gateway checks account/session state before
  protected requests; UserService repeats it to prevent direct-call bypasses and
  verifies targets on graph writes. Existing role/ownership checks remain. Internal
  credentials and client-supplied identity headers are stripped before proxying.
  Suspended accounts cannot start new operations with still-valid access tokens;
  already-admitted work may complete. Authority unavailability fails closed with 503.
- AuthService has PATCH /auth/accounts/:id/status for current active admins. Account
  deletion now goes through AuthService. Database triggers write versioned account
  snapshots to an outbox in the same transaction; publisher sends account.events
  through Kafka; UserService ignores duplicate/stale snapshots. Migration backfills
  existing accounts. Search projection has eventual visibility; write checks use
  current authority. No sensitive account fields are exposed in social search.
- Flutter requires username onboarding after real login and opens friend management
  from “Mời bạn”. Search has a 350 ms debounce, stale-response protection, pagination,
  incoming/outgoing requests, Friends/Request Sent, block/unblock and unfriend.
  User API requests share refresh-token rotation with logout state.
- Config: provision INTERNAL_SERVICE_TOKEN (same random 32+ chars in each Node
  service's own environment); KAFKA_BROKERS and ACCOUNT_EVENTS_TOPIC in Auth/User;
  AUTH_SERVICE_URL in Gateway/User. Apply new Auth/User migrations before use
  (TYPEORM_MIGRATIONS_RUN=true). Auth/User default to loopback binding; explicit
  container bindings need private ingress. Actual .env/secrets and project databases
  were not modified. See docs/adr/ADR-006-user-social-and-account-access.md and
  docs/specs/user/social.md for API and deployment details.
- Verification: all three service/common builds passed; 178 backend tests passed,
  including 22 PostgreSQL/HTTP/Kafka integration tests on disposable infrastructure.
  Covered username races, unauthorized transitions, rollback, simultaneous opposite
  requests, accept/cancel, accept/block, send/accept, safe search, authoritative
  suspension despite stale projections, deletion, Kafka delivery and stale replay.
  Flutter analysis passed, 39 tests passed, and Android debug APK built successfully.
  No live provider login or migration against the project's databases was performed.

### Follow-up — 2026-10-30: UserService development startup

- Aligned UserService tooling with Auth/Gateway: Nest CLI 11.0.24 and schematics
  11.1.0. The previous CLI 12.0.8 dependency graph failed loading the exported
  @angular-devkit/core/node entry point. The CLI 11 toolchain runs on the existing
  Node 24.13.0 installation. Added prestart:dev to build libs/common first.
- Verified npm run dev: watch compilation reports zero errors, Nest starts, and
  the account-events consumer joins Kafka. Stopped the verification server afterward.
- During the preceding compiled-server startup check, automatic migrations applied
  UserSocial1793145600000 to the project's users database. Confirmed display_name,
  username, and the migration history entry. This supersedes the earlier note that
  no project database migrations had been run; Auth migration status was not checked.

### 2026-10-30: Username profile links

- Added authenticated GET /users/profiles/by-username/:username with exact,
  case-normalized lookup, safe profile fields, relationship state/request ID, and
  SELF. Blocks/unavailable profiles remain generic 404; reads never create requests.
- Flutter accepts cold/warm /@username routes, preserves the destination through
  login and username onboarding, and renders relationship-specific actions. Added
  copy-profile-link on the personal tab and profile navigation from friend lists.
- Chosen host: loccoc.bus-ticket.xyz, Cloudflare Pages. Android manifest and iOS
  associated-domains settings use this host. deploy/profile-links contains a static
  browser fallback and a generator using actual signing fingerprints/Apple Team ID.
  Prepared .codex-output/profile-links-site.zip for the current Android DEBUG APK.
  DNS/Pages were not deployed; iOS association/signing still needs the Apple Team ID.
- Verification: User build/lint passed; 41 User e2e tests passed on isolated
  PostgreSQL (the optional Kafka integration test skipped); Flutter analyze clean,
  all 47 Flutter tests passed, including 8 new link tests, and debug APK rebuilt.
  OS domain verification awaits real HTTPS hosting; iOS build was not run on Windows.
  See docs/specs/user/profile-links.md for deployment and identifier requirements.

### 2026-10-30: Phone validation response

- AuthService accepts phones in international +country-code format, with formatting
  punctuation stripped; Vietnamese 0375456123 is submitted as +84375456123.
- Invalid phone shape now returns 400 / INVALID_PHONE_NUMBER instead of 409, with
  an actionable format example. Registration and OTP flows share this validation.
- Added HTTP regression tests for invalid local-format input having no account/OTP
  side effects and normalized international phones retaining duplicate protection.
  See docs/specs/auth/phone-format.md. No migration is required.

### 2026-10-30: Development OTP troubleshooting

- OTP_SENDER still binds ConsoleOtpSender: development codes appear only in the
  AuthService terminal, not in real inboxes. Registering an existing email returns
  the generic accepted response without issuing a new code; use POST /auth/resend-otp
  (60-second cooldown, five sends/hour). Added regression assertions for this path.
- Account event publisher explicitly selects Partitioners.DefaultPartitioner,
  preserving KafkaJS 2 behavior while removing the partitioner selection warning.
  KafkaJS 2.2.4 requestQueue scheduleCheckPendingRequests can pass a negative delay
  to setTimeout when throttledUntil is zero; Node clamps it to 1ms and warns. This
  dependency warning is unrelated to OTP issuance and was not suppressed globally.

### 2026-10-30: Root username URLs and live Pages verification

- Switched profile sharing, Dart cold/warm routes and Android intent matching to
  https://loccoc.bus-ticket.xyz/username. /@username is no longer accepted. The
  visible @username labels in the UI remain profile handles. iOS association
  generation now matches single-segment paths excluding root and nested paths.
- User configured loccoc.bus-ticket.xyz -> loc-coc.pages.dev. Live HTTPS checks
  confirmed assetlinks.json returns 200 JSON and matches com.example.mobile_app and
  the debug signing fingerprint; /nhan_nguyen returns 200 HTML. No DNS edits made.
- Eight profile link tests passed and the Android debug APK was rebuilt. Real-device
  domain verification/deep-link launch remains to be performed after installing it.


### 2026-11-02: Settings and login history UI

- Added Profile -> Settings and Privacy -> Login History, showing server-provided
  device hints, IP, login/last-use/expiry/revocation timestamps, current-session
  badge and active/revoked/expired states. Includes refresh, pagination, retry and
  empty state. Inactive entries cannot be revoked again from UI.
- Added GET /auth/sessions/history with owner/purpose-scoped pagination and safe
  fields, reusing the existing Gateway auth mapping. New additive LoginHistory
  migration backfills available sessions and captures session insert/update in
  the same transaction. History survives expired-session removal; retain 90 days
  plus any older still-active entries. Hourly cleanup prunes old inactive history.
- Confirmed remote logout refreshes the row. Self logout invalidates local saved
  credentials while keeping account identity, disposes push/navigation state and
  returns to the chooser without offering to retain the revoked session. Final
  authentication failures take the same route after normal token refresh handling.
- Verified: AuthService build, 75 unit tests, 43 API/integration tests (18 real
  PostgreSQL session/history cases), Flutter analyzer clean, 99 Flutter tests and
  Android debug APK build. Live Gateway verified history and revoked timestamps;
  all new verification sessions were revoked. Existing app sessions were not
  targeted. iOS and physical-device UI/push validation remain unperformed.
- Restarted AuthService, applying the additive migration with existing migration
  configuration. Logs: logs/auth-login-history.stdout.log and matching stderr.log.
  No secrets changed. Already-deleted history cannot be backfilled. See ADR-011
  and docs/specs/auth/login-history.md.

### 2026-11-02: Active session management API

- Added GET /auth/sessions?limit=20&cursor=... and DELETE /auth/sessions/:id
  through the existing Gateway auth mapping. Lists only owned, nonrevoked,
  unexpired sessions with bounded device hints, IP, timestamps and isCurrent.
  No token/hash fields or administrator ownership bypass; responses use no-store.
- Targeted revocation locks the owned session and revokes all its refresh tokens
  atomically, matching refresh lock order. Redis invalidation publishes only
  after commit; database authority and push-session checks deny revoked sessions
  even if publication fails. Foreign/missing IDs share 404; repeat owned revocation
  is a no-op. Self-revocation is supported and marks isCurrent:true.
- No migration or Flutter UI change. Existing absolute expiry and hourly cleanup
  remain; this is not a long-term login history feature. ADR-010 and
  docs/specs/auth/session-management.md document the contract.
- Verified AuthService build, 75 unit tests and 37 API/integration tests (including
  12 new isolated PostgreSQL/Gateway cases). Live Gateway checks passed for list,
  foreign ownership, selected/self/repeat revocation and access/refresh rejection.
- Restarted only AuthService to load routes, leaving existing sessions in place.
  Runtime logs: logs/auth-session-management.stdout.log and matching stderr.log.
  All newly created verification sessions were revoked; no user app session was
  targeted. No secrets/configuration changed.

### 2026-11-02: Social home count and account search

- Added authenticated GET /users/me/social-summary through the existing Gateway
  users mapping; returns the exact visible accepted friend count. Pending, blocked,
  suspended/deleted and unnamed accounts are excluded. No new database schema.
- Profile displays the API count, unknown/error/retry states and refreshes on
  resume, pull-to-refresh, profile entry and return from social screens. Number
  opens the real friends list. Both duplicate hard-coded profile friend totals
  were replaced.
- Added prominent home account search entry, reusing debounce, pagination,
  stale-response protection and safe username profiles. Redesigned the foreign
  profile card and relationship section. Plus now indicates future content
  creation instead of opening account search.
- User explicitly deferred all moments/posting work. No content migration or API
  was added. ADR-009-social-home-and-search.md and specs/user/home-and-search.md
  describe the final scope.
- Verification: UserService build and 25 unit tests passed; isolated real PostgreSQL
  social/Gateway suite 24 passed (one Kafka test skipped); Flutter analyzer clean,
  full Flutter suite 90 passed. Live Gateway reports one friend for each authorized
  antony2/antony4 test account; verification sessions logged out.
- Android debug APK built successfully with the new interfaces. iOS/device UI
  validation was not run in this Windows session.

### 2026-11-02: Remembered accounts and persistent mobile sessions

- Account identity is now always remembered on mobile. Removed storage choices
  from password/Google login. Session-retention consent is requested on logout
  only when the departing account has no valid saved session.
- Shared Home/onboarding dialog offers save, identity-only logout, or cancel.
  Retained logout skips the question next time, keeps the server session, strictly
  detaches push and returns to the chooser without automatic re-entry. Identity-only
  logout revokes the server session while preserving the account entry.
- The chooser labels saved-session/identity-only states and separately offers
  revoking a saved session (keep account) and removing the entire device entry.
- Origin-scoped flutter_secure_storage vault persists refresh credentials only,
  never passwords/access tokens. Serialized refresh consumes the durable token
  before rotation and awaits replacement persistence; interrupted refresh requires
  login again. Saving at logout atomically persists token plus inactive state.
- Navigation/profile state and push listeners are detached on account changes;
  outstanding push registration completes before strict detachment.
- Android backup is disabled; iOS device-only Keychain has an installation marker
  to prevent inheriting credentials after reinstall. Biometrics are not included.
- Decisions/behavior: docs/adr/ADR-008-remembered-accounts.md and
  docs/specs/auth/remembered-accounts.md. iOS/device push checks remain required.
- Verification after logout interaction update: analyzer clean, 87/87 Flutter
  tests passed, Android debug APK built successfully.

### 2026-11-02: Live friendship and notification verification

- Verified authorized antony2/antony4 test accounts through the running Gateway:
  send/accept in both directions, duplicate and authorization rejection, notification
  ownership, seen/read counts and idempotent read timestamps.
- Verified inbox delivery while the recipient's verification session was logged out,
  then successful retrieval after login. This does not verify device offline push.
- Four source outbox events were published and four matching inbox notifications
  persisted. Accounts remain friends; verification sessions were logged out.
- Actual FCM/device delivery remains unverified: zero registered devices/jobs and
  missing configured secrets/firebase-admin.json. No secrets/configuration changed.
- Evidence: docs/specs/notification/live-verification-2026-11-02.md.

### 2026-10-30: Flutter self-serve account deletion

- Added `UserApiClient.deleteAccount()` sending `DELETE /users/me` with bearer token and automatic token refresh upon encountering 401.
- Added `GoogleAuthService.clearSession()` exposing local session teardown and adapter sign-out.
- Implemented **Xóa tài khoản** button on Profile tab in `HomeScreen` with confirmation dialog warning users that the account will be permanently disabled and unrecoverable.
- Multiple-click prevention: button disables while deletion is in flight (`_isDeletingAccount` flag) with inline loading indicator.
- Success flow: clears `ProfileLinkSession`, clears `GoogleAuthService` session, resets navigator stack to `AuthScreen` via `pushAndRemoveUntil`, and shows success snackbar.
- Failure flow: session is preserved, user stays on `HomeScreen`, button resets from loading state, and actionable error message is shown via `userError`.
- Architecture compliance: soft delete is preserved (`deleted_at = now()` in PostgreSQL `accounts` table, broadcast via Kafka `account.events` outbox to `user-service` projection); no hard deletion performed.
- Verification: 54 / 54 Flutter tests passing (including 7 new tests in `test/account_deletion_test.dart`), `flutter analyze` clean (0 warnings), `flutter build bundle` clean. Backend test suites (`user-service`: 25 passed, `auth-service`: 75 passed) all green.

### 2026-11-10: Rolling display-name cooldown (Q2)

- Implemented the approved rolling 30-day policy for display names. Initial
  nonempty naming and saving an identical trimmed/NFC name do not count. Blank/null
  profile names cannot reset the allowance. Immutable usernames are unchanged.
- Profile updates and username onboarding share a PostgreSQL row-locked writer.
  Counted timestamps use database time; concurrent renames cannot consume the same
  allowance. Rejected names roll back the entire profile/username request.
- Admin overrides require the admin role, preserve the user's cooldown timestamp
  (including database precision), and atomically log actor/target/old/new/time.
  Admin-only GET /users/:id/display-name-history provides paginated audit records.
- GET/PATCH profiles and cooldown conflicts expose nextDisplayNameChangeAt.
  The existing Gateway /users mapping was verified without adding a redundant route.
- Flutter's Profile > Edit profile now edits display names, shows the policy/next
  date, prevents repeated submissions and refreshes displayed/cached profile names.
- Migration DisplayNameCooldown1794268800000 preserves names, adds a nullable
  last counted-change timestamp and a durable audit table. It is registered for
  startup/explicit migrations; no historical changes are inferred for existing users.
- Verified: all four NestJS services build; UserService 62 unit tests and 56 E2E
  tests passed (real PostgreSQL, JWT authority and Gateway). Six unrelated Kafka/
  outbox integration cases were skipped by their existing environment gates.
  Gateway 16 E2E tests and 17 focused Flutter tests passed; UserService lint,
  Flutter analyze and diff whitespace checks are clean.
- Decision/spec: docs/adr/ADR-013-display-name-cooldown.md and
  docs/specs/user/display-name-cooldown.md. Smart-discovery decisions were
  subsequently confirmed as recorded below.

### 2026-11-10: Smart friend discovery product decisions confirmed

- Updated ADR-012 and the discovery specification with the user's follow-up
  design and approval of review questions 1/2/4/5; question 3 selects a 30-day
  bilateral suggestion cooldown after unfriend. The initial dismissal was 90 days
  one-way and changed to 14 days on 2026-12-13. Reject is 30 days bilateral and
  cancel is 7 days bilateral. These do not block
  manual search/invitations; pending excludes recommendations.
- Privacy flags default true. Hidden intermediaries lose identity/count at the
  final PostgreSQL check. A hidden target's entire mutual section is suppressed
  across profile/search/suggestion cards; the target can still view permitted
  mutuals elsewhere. Stale third-party ranking influence remains accepted.
- Search: exact @username, name relevance, graph proximity. Suggestions prioritize
  2-hop then 3-hop fill, with connection score within groups. Keep Home search;
  add a Friends tab, privacy settings and cold-start link sharing/QR guidance.
- Cache TTL starts at 10 minutes, graph-lag budget at 30 seconds, both configurable.
  Neo4j failure allows unexpired Redis suggestions within the freshness budget
  after final filtering; Redis failure/excessive lag shows maintenance. Text search
  continues through PostgreSQL without mutual data during either dependency failure.
- Preserve notification-only social.events and existing account.events; add
  social.graph.events, canonical pair versions/durable watermarks and independent
  profile versions. Accept rare stale Redis publication without cross-store
  generation coordination; PostgreSQL eligibility checks remain mandatory.
- Local Neo4j Compose setup is part of the design; super-node handling is deferred.
  This update changes documentation only. No runtime feature, migration, Docker
  configuration or production data was changed; implementation checks remain pending.

### 2026-11-10: Smart friend discovery implemented and verified

- Added SmartDiscovery1794355200000, preserving existing users/relationships:
  unaccent/trigram normalized-name search, true/true privacy defaults, independent
  profile/pair versions, durable cooldown feedback, separate graph outbox,
  projection offsets, refresh queue and viewer-bound expiring cursor sessions.
- Existing SERIALIZABLE social mutations now lock canonical pair rows. Source
  triggers write full pair/profile snapshots transactionally, including admin,
  onboarding and deletion of graph relationships. Notification-only social.events
  and its publisher remain unchanged. Independent social.graph.events/account.events
  consumption applies account/profile versions separately and retains pair watermarks.
- Added private authenticated Neo4j 5.26.33 Community Compose service and HTTP
  adapter, persistent volume, health check and three-second transaction timeout.
  Runtime bootstraps/reconciles from source snapshots, monitors progress/backlog,
  periodically refreshes Top-500 Redis lists and uses generation-checked Lua with
  ownership-token locks. TTL 600 seconds and conservative lag budget 30 seconds
  are configurable. Source eligibility checks remain authoritative after stale
  graph reads or Redis generation loss; no neighbor invalidation/super-node policy.
- Added Vietnamese q/cursor search alongside preserved username/page search,
  recommendations/dismiss, privacy and mutual-detail APIs. All routes use existing
  Gateway users mapping. Final PostgreSQL reads recheck relations/privacy/feedback;
  mutual count is exact and candidate lists identify projection gaps with partial.
  Hidden/unavailable evidence has no numeric count. Dependency outages preserve
  text search; unexpired suggestions serve only within the freshness policy.
- Flutter has Home name/username search, a separate Friends tab with suggestions,
  dismiss, privacy settings, profile/card mutual summaries/detail, cold-start
  link copy/share plus QR and stale-response suppression after local block.
- Verified: UserService build, 73 unit tests and 87 E2E/integration tests passed
  without skipped cases, including real PostgreSQL/Neo4j/Redis/Kafka and Gateway
  authentication/ownership checks. Flutter analyzer clean, 114 tests passed and
  Android debug APK built at MobileApp/build/app/outputs/flutter-apk/app-debug.apk.
  Compose config and documentation links/whitespace verified. Existing Firebase
  Android plugin emits a future Kotlin migration advisory; current APK build passes.
- Tests used a dedicated disposable database/schema, isolated Neo4j container,
  unique Kafka topics/group and UUID-scoped Redis keys; temporary resources were
  removed. Existing local .env secrets and live business tables were untouched.
  Existing-environment activation requires matching new NEO4J_PASSWORD values in
  root/UserService local .env, Neo4j startup, the registered migration and a
  UserService restart. iOS/device interaction and workload benchmarks remain
  unverified. Full API/deployment/rebuild/rollback guide:
  docs/specs/user/smart-discovery-operations.md; product decisions: ADR-012.


### 2026-11-10: Smart discovery hardening [1]–[8]

- Replaced destructive pair cache invalidation with generation-incrementing Lua
  pruning that preserves remaining PTTL/IDs, including delayed Kafka pair events.
  Dismiss touches only its viewer. Flutter changes only affected cards/search
  relationship state and retains loaded pages/cursors. Block acknowledgement also
  advances the response epoch to reject reads begun while the write was in flight.
- Search retrieves global PostgreSQL candidates once, parallel with Neo4j, then
  ranks a bounded ID union with current PostgreSQL visibility/text checks. Query
  normalization strips @, NFC-normalizes and collapses whitespace before minimum
  length validation in both DTO/repository and Flutter.
- Added DiscoveryRefreshLeases1794441600000 after SmartDiscovery: priority 0/1/2,
  request revisions, token/30-second leases and retry availability. On-demand
  upserts promote work while preserving its original queue position. Atomic
  SKIP LOCKED claims commit before up to three concurrent computations; only
  matching completed leases/revisions are acknowledged. Locked/failed/stale work
  is retained and newer requests survive old worker completion. Monitoring and
  refresh loops run independently to prevent graph work delaying health checks.
- Two-hop candidates now score only distinct eligible common bridges. Three-hop
  traversal runs only to fill remaining Top-500 slots, excluding two-hop IDs.
  Bootstrap uses UUID tuple keyset; Kafka checks listTopics before creating the
  graph topic. Typed discovery environment validation requires URL/password when
  enabled outside tests. Blocking an existing friend writes bilateral UNFRIEND
  30-day feedback transactionally; repeated block does not extend it.
- Home retains FriendsScreen/subtab state in IndexedStack with lazy first load.
  Unchanged profile return keeps pagination; changed peers refresh individually.
  Profile buttons moved below names; zero/hidden/unavailable mutual chips omitted.
- Verified required checks: shared/common and all four Node service builds PASS;
  UserService lint clean and 91 unit tests PASS; AuthService 77 unit tests PASS;
  Gateway 16 E2E PASS; UserService full-stack 94 E2E PASS with 0 skipped; Flutter
  analyzer 0 issues and all 121 tests PASS. git diff whitespace check is clean.
- Reusable scripts/verify-discovery-e2e.mjs generates process-only credentials,
  starts UUID-named disposable PostgreSQL 17/authenticated Neo4j 5.26.33 on random
  loopback ports, sets all test URLs, invokes npm test:e2e and removes containers
  in finally. Tests use UUID-scoped Redis keys/Kafka topics and isolated schemas.
  Real Gateway tests verify both search branches, exact username/graph ranking,
  actual mutuals, preparing->ready, maintenance and preserved remaining cards
  after send/dismiss; queue tests cover claims/ownership/revisions/lock contention.
- Existing .env/secrets/live business data were not changed. Current local Neo4j
  password/URL are not configured; activation requires local configuration and
  both registered migrations. Physical-device/iOS checks, a new APK build,
  workload benchmarks and super-node policy are outside this follow-up.
- Evidence: docs/specs/user/smart-discovery-hardening-report.md; updated ADR-012,
  smart-friend-discovery.md and smart-discovery-operations.md.

### 2026-11-13: Merge Home mới với camera/editor và local photo publishing

- Giữ Google login, ProfileLinkScope, hồ sơ, bạn bè, thông báo và quản lý tài khoản khi giải quyết merge conflict.
- Home mới mở CaptureMomentScreen → PhotoEditorScreen; chủ bài lấy từ AuthSession.
- 5 filter và caption được vẽ vào PNG 1080 px; POST /posts/photos có requestId để retry không tạo trùng.
- Spring lưu PNG tại Downloads/LocCoc/posts và metadata vào posts.moments; GET /posts/media/{id}.
- Cả gateway hỗ trợ JSON ảnh tới 8 MiB; route bài đăng tiếp tục chưa yêu cầu token theo scope phát triển đã thống nhất.
- Postman hai collection có publish/read photo. Bài local chưa gửi tới danh sách bạn bè.
- Kiểm chứng: Flutter analyzer sạch; suite 114 test qua, thêm test transport PostApi qua; regression retry filter/caption không đổi qua; post-service 15 test; Spring gateway 20 test; Nest proxy 3 test và build qua.
- Smoke PostgreSQL thật: c83fa5a8-4111-4936-8c43-6beb784df418.png, GET 200, retry cùng ID, bản ghi tồn tại trong moments. Post-service thử nghiệm 18087 đã dừng.

- Android debug APK build thành công; Gradle lần đầu khoảng 12 phút. Review độc lập phát hiện no-op filter/caption làm đổi requestId; đã sửa và regression test qua.

### 2026-11-13: Ranked Home feed

- Home scrolls into real posts, refreshing and scrolling to feed after publishing. Own unseen recent (default24h) → friends unseen → own older unseen → seen; newest first within each group.
- post-service GET /posts/feed and PUT /posts/{id}/seen require bearer identity via user-service GET /users/me/feed-audience, filtering current accepted active nonblocked friends. No cross-database reads.
- post_views persists first-view history. Snapshot-aware keyset pagination keeps traversal stable during seen writes; expired cursors restart the feed. POST_FEED_OWN_PRIORITY_HOURS is configurable.
- Mobile only records loaded images at >=50% visible for one continuous second while active and foreground; hides/scroll interruptions reset dwell. Existing Google/profile/friend/camera/editor flows retained.
- Legacy publish/media remain development JWT-free endpoints; feed access is authenticated. Deploying these changes requires restarting user-service and post-service. Development ddl-auto=update creates post_views; manual schema SQL is supplied for validate mode.
- Verified: Flutter123 tests, post-service20 tests, feed5 tests on real PostgreSQL with disposable schema, audience real PG1, gateway Nest4 and Spring20. Test scaffolds isolate their data; no user data removed.
- Android debug APK built successfully after feed integration; flutter analyze reports no issues. No service was left running by this task.
### 2026-11-14: Resolve main merge into filter_service

- Resolved all 9 merge conflicts while retaining AI multipart upload/response streaming,
  client disconnect cancellation, IP rate limiting and all routes from main.
- AI MVP remains public as specified by UC-07; existing account checks remain on
  protected routes. Both JSON and raw proxy paths strip spoofed service/user headers
  and replace forwarding headers with the gateway-derived client IP.
- Preserved main's service-scoped environment validation and Redis lifecycle handling;
  restored AI upstream URL and numeric limiter validation/defaults to gatewayKeys.
- Combined workspace packages/scripts and lockfile dependency graphs. Aligned shared
  AI NestJS dependency resolutions with libs/common to avoid duplicate HttpException
  classes turning validation/provider errors into HTTP 500 responses.
- Verification: common plus Gateway/Auth/User/Notification/AI builds passed; Gateway
  unit 6/6 and E2E 32/32; AI unit 60/60 and E2E 13/13. Gemini provider is mocked in
  tests; no paid generation or live webhook/tunnel changes were performed.

### 2026-11-14: Merge main into chat-service

- Merged main at 3570d0d (also the fetched origin/main) into chat-service;
  resolved all 9 conflicting files while preserving chat REST/Socket.IO and the
  camera/photo publishing/AI features from main.
- Kept CHAT_SERVICE_URL validation/defaults and chat workspace build/start/migration
  scripts. Combined both dependency graphs and retained matching NestJS runtime
  resolutions for shared libraries. Flutter retains both camera and socket_io_client.
- Chat REST still requires verified Bearer identity. Regression tests verify missing
  and invalid credentials are rejected and forged user/service headers are stripped.
  AI retains main's public MVP contract and five-request IP limit; client-supplied
  forwarded IP headers cannot bypass the limiter when the gateway is accessed directly.
- Verification: common plus Gateway/Auth/User/Notification/AI/Chat builds passed.
  Gateway: 6 unit + 36 E2E; Chat: 5 unit + 27 E2E, including real PostgreSQL in a
  disposable container and Socket.IO clients; AI: 60 unit + 13 E2E with mocked Gemini.
  Flutter analyzer clean and all 147 Flutter tests passed. Android emulator/device
  interaction and a paid Gemini generation were not part of these automated checks.

### 2026-11-14: Merge main into feature/friend-suggestions

- Resolved nine conflicts against main at 97f7181 while retaining friend discovery,
  privacy/feedback, profile avatar/cover uploads and the branch's session boundaries.
  Integrated main's chat, camera/photo publishing and Gemini image filtering.
- Combined both raw media upload paths (5/10 MiB limits, quota, 60-second upstream
  deadline) and AI streaming/cancellation. Preserved all gateway routes and added
  regression checks that Python AI2 is not exposed through /ai-search.
- User-approved final decision: Gemini remains /ai at 8082; posts remain at 8087;
  Python AI2 code/examples/scripts default to 8088 with separate reserved
  AI_SEARCH_SERVICE_URL. AI2 Gateway integration is deferred until verified identity
  and user_id ownership checks exist. ADR-015 and ai-services-coexistence.md record
  the decision. Existing .env files, secrets and live deployments were preserved.
- Kept both Spring Gateway regression cases and the 8 MiB body default required
  by photo posts. Retained upload-specific limits, timeouts and multipart settings.
  Home keeps friend-tab state, avatar viewing and session replacement cleanup;
  chat controllers are disposed before an account replacement.
- Verification: all seven Node workspace packages built; Flutter analyzer clean,
  322 Flutter tests passed. UserService: 125 unit, 94 discovery/social E2E plus
  9 media E2E (separate PostgreSQL/S3 run), clean type-aware lint and one real Node
  shared-guard smoke test. AuthService: 77 unit; Gateway: 6 unit + 45 E2E;
  Gemini AI: 60 unit + 13 E2E; Spring Gateway: 21 tests. Python configuration and
  search helper parsed successfully without loading models or using provider APIs.
- PostgreSQL, Neo4j, Redis, Kafka and S3 verification used disposable containers;
  all were removed. No live user data, emulator interaction or AI model inference
  was used for these checks. Small existing Dart lint issues and the incoming
  shared-guard test's unawaited test registration were corrected.


### 2026-11-15: Resolve main merge into api-gateway

- Resolved five conflicts, preserving ranked feed alongside main chat, profile and session management. Feed activity and pagination use HomeTab.home after the navigation enum migration.
- Auth API accepts both posts and chat, retaining Retry-After and display-name cooldown error metadata. Kept portable post media defaults and feed configuration.
- Verification: Flutter analyzer clean; all 330 Flutter tests passed; post-service Maven tests completed successfully.


### 2026-11-15: Post photos on SeaweedFS/S3 with authenticated publishing

- New post photos use a private S3-compatible bucket and stable `posts/{uuid}.png` keys; database/media URLs remain unchanged. Added storage abstraction, independent PNG validation, bounded requests and conditional writes. Read-only legacy fallback applies only to NoSuchKey.
- POST /posts/photos now requires Bearer JWT verified through user-service /users/me and rejects mismatching ownerId. Mobile passes its current UserApiClient through Home/camera/editor, sends Bearer tokens and retains refresh/retry/session invalidation behavior. Gateway forwarding and Postman examples updated.
- Independent review identified lost-PUT-ack retry failure; fixed with verified owner/photo/caption metadata reconciliation. Recovered objects are never removed on DB rollback. Single-process publication locking remains; distributed exactly-once publishing is not claimed.
- User explicitly authorized creating local-only storage credentials and a persistent SeaweedFS deployment. Credentials are in ignored `.env.post-media.local` (never printed or committed); standalone `compose.media.yaml` runs the existing media-store service with volume `loccoc_media_data` and loopback S3 port 9000.
- Located 10 legacy PNGs in the user's Downloads/LocCoc/posts directory; D:/LocCoc/posts did not exist. Migrated all 10 into private `loccoc-posts`, verified SHA-256, and kept every original. Reverified identical=10, pending=0, failed=0 after both container and Docker Desktop restart. Local read fallback is now disabled.
- Verification: 32 post-service tests including real SeaweedFS integration passed; 333 Flutter tests passed and analyzer clean; Nest gateway 5 tests and Spring gateway 21 tests passed; migration 7 tests passed including symlink rejection. Postman JSON and git diff checks passed. Production IAM cryptography is reused, not reimplemented; HTTP auth tests use a controlled IAM upstream.
- Restart/rebuild post-service and MobileApp to use changed code. SeaweedFS remains running; no existing post metadata or source images were deleted. See ADR-016, docs/specs/post-s3-storage.md and post-service/README.md.


### 2026-11-15: Repair local notification database setup

- notification-service/.env correctly targeted PostgreSQL 127.0.0.1:5433, database notifications and dedicated notification_service role, but the existing local PostgreSQL volume contained neither. Confirmed authentication error 28P01 before repair.
- Created only the missing role/database using the existing service-local password without changing any .env or existing database data. Applied the notification migration through a controlled TYPEORM_MIGRATIONS_RUN=true startup.
- Verified authenticated database connection, TypeScript build and Nest application startup. Stopped the verification process so normal startup can bind port 8084. Existing Docker volumes were preserved.


### 2026-11-15: Photo caption input contrast

- Fixed white caption text inheriting the app light input background: the editor caption field now explicitly uses a dark fill and white cursor.
- Regression test uses AppTheme.lightTheme and checks WCAG 4.5:1 text/background contrast; observed failure before fix, all four photo editor widget tests pass after fix.


### 2026-11-15: Single-post vertical mobile feed

- Removed duplicate caption under published photos; image-embedded captions remain. Feed now pages vertically with one post per viewport and prefetches near the end. Preserved retry/loading/empty/end and view dwell behavior.
- Regression covers swipe to the next author without two posts visible, no duplicate caption, and feed refresh after publishing. All 335 Flutter tests passed; analyzer clean for changed Dart files.


### 2026-11-15: Restore mobile login after restart

- LoginForm previously passed retain=false for password and Google login, preventing secure active-session restoration. It now retains the active refresh credential through the existing origin-scoped AccountVault. Passwords/access tokens remain memory-only.
- Restart restores through existing server-validated refresh rotation and ProfileGate/Home navigation; revoked/expired credentials fail closed and explicit logout clears auto-entry. Existing sessions without retained credentials need one new login after this update.
- Regression simulates login followed by new vault/coordinator and automatic Home navigation. Updated Google logout expectation for an already retained session. All 335 Flutter tests passed; analyzer clean for login and restart regression files.

### 2026-11-15 — Mobile camera-first Home
- Home now embeds the capture surface on black, opens camera on entry, and exposes gallery, shutter, flash, flip, friends, notifications and profile. Four existing destinations remain in a dark capsule navigation.
- “Một chút hôm nay” moved into the scrollable Friends list; entries remain the existing placeholder stories. History opens the vertical one-post feed, now readable on a dark background. Search/chat/logout remain available in Profile.
- Camera ownership follows foreground, visible route and selected tab. Separate capture and editor suspension prevents notification refreshes from cancelling in-flight shots; failed capture preserves its error. Gallery reuses bounded image validation and forwards the authenticated UserApiClient to the editor.
- Regression coverage includes lifecycle, gallery cancel/select, session forwarding, capture failure/concurrent parent refresh, feed refresh and 200% text layout.
- Verification: 341 Flutter tests passed (concurrency 1); flutter analyze reports no issues. Widget layout verified at phone sizes and 200% text; native camera/gallery still require device runtime permissions.

### 2026-11-15: Fix post-service compile and user-service locked logs

- Corrected AWS SDK Region import from `software.amazon.awssdk.region` to `software.amazon.awssdk.regions`; existing Maven dependencies already include the required class.
- Disabled Nest `deleteOutDir` in user-service so build/watch does not unlink locked local startup logs in dist on Windows. Documented logs/ placement and manual cleanup after source removal/rename.
- Reproduced both failures before the fixes. Verified Nest build succeeds with the locked log retained; all 125 user-service unit tests passed. Maven test completed successfully: 31 passed, one S3 integration test skipped because POST_S3_TEST_ENDPOINT was not set.
- No application services were restarted; the user will restart them manually.

### 2026-11-16 — Inline Home feed and dark tabs
- Camera is page zero of one vertical Home pager, followed by own/friend posts from the existing feed API, one post per page. History advances to page one; returning to page zero reactivates the camera. Pagination and dwell tracking reuse the feed controller/widgets.
- Home, Friends, Memories and Profile now share black scaffold backgrounds, dark cards/input surfaces and high-contrast text through scoped HomeColors. Authentication routes retain their existing theme.
- Added swipe-through-own/friend-posts and camera-return regression coverage; updated all-tab dark theme assertions.
- Compact camera layouts explicitly advance to the feed after an upward drag past their internal scroll boundary. Missing/failed image tiles use themed dark surfaces. Full suite passed 341 tests before these two edge fixes; all 8 affected camera/feed tests passed after fixes.

### 2026-11-16 — Centered posts, persisted reactions and author chat
- Post pages now center a bounded square photo with author/relative time below and an interaction strip. Controls remain visible at 320px/200% text; existing vertical paging and dwell rules remain.
- Message action opens the author's existing/direct chat via ChatApi and the current JWT session, then uses ChatDetailScreen's send/retry behavior. Self-message action is hidden; opening a conversation never sends text automatically.
- User chose persisted post reactions. post-service now exposes authenticated GET /posts/{id}/reactions and idempotent PUT/DELETE /posts/{id}/reaction. Table post_reactions stores one emoji per viewer/post; current audience and soft-deletion checked on all operations, writes serialized on post row. Existing legacy reactions table/photos remain intact.
- Supported emoji: 💛 🔥 😍 😂 👏; same selection removes, another replaces. Mobile displays confirmed counts/selection, keeps prior state on failure, and handles modal route reactivation before submitting expanded-picker choices.
- Restart post-service to load API/create the new table with local ddl-auto=update; validate deployments apply the dedicated CREATE TABLE/INDEX documented in post-service README. Existing gateway proxy carries all methods without a production route change.
- Verification: 346 Flutter tests passed; post-service reports 36 passed plus one unrelated S3 integration test skipped; Spring gateway 22 passed, including reaction GET/PUT/DELETE with bearer forwarding.
- Final flutter analyze: no issues. Home-level regression verifies expanded reaction picker, JWT direct-conversation target, no automatic message on open, and explicit send.


### 2026-11-16 — Local Neo4j activation
- Pulled the existing project image neo4j:5.26.33-community and started loccoc-neo4j-1 with persistent loccoc_neo4j_data; HTTP 127.0.0.1:7474 and Bolt 127.0.0.1:7687.
- Added compose.neo4j.yaml matching the main Neo4j service so it can run independently of missing unrelated PostgreSQL environment variables: docker compose -f compose.neo4j.yaml up -d --wait neo4j.
- Configured generated local Neo4j credentials in root .env and user-service/.env, without committing or logging the password. UserService uses http://127.0.0.1:7474; restart it to reload environment. No business migrations were run.
- Verified Compose configuration, container healthy state, authenticated HTTP RETURN 1 query, Bolt protocol handshake, and matching UserService credentials. Operations guide documents startup and persistence precautions.

### 2026-11-16 — Prevent self-reactions
- Mobile disables reaction actions on own posts while showing received counts. Backend rejects owner PUT/DELETE with 403 using the authenticated viewer. Historical self-reaction rows remain intact but are excluded from summaries.
- Local database inspection found 2 rows in posts.public.post_reactions (one self, one other-author reaction); legacy reactions had zero rows. The current API writes post_reactions. No database rows were modified during investigation.
- Verification: 7 PostReactionApiTests passed, including persistence and legacy self-reaction exclusion; 5 Flutter interaction/chat tests passed.

### 2026-11-16 — Post replies with image context
- [ADR-019](docs/adr/ADR-019-chat-post-image.md) records the approved image-reference design.
- Home opens author chat with image preview; first queued reply includes postId. ChatMessage carries nullable postAttachment in optimistic state, retries, history and realtime. Subsequent text messages do not inherit the attachment. Images resolve only validated /posts/media/UUID paths against the configured gateway origin and have an unavailable fallback.
- post-service GET /posts/{id}/chat-reference verifies JWT audience, peer ownership constraint and deletion; returns stable postId/ownerId/mediaKey. chat-service verifies recipient ownership and persists metadata in messages.post_attachment via additive migration AddPostAttachment1794787200000. A committed retry deduplicates before source revalidation; changing/removing attachment with the same client ID returns 409.
- Spring gateway previously lacked chat REST routing. Added /chat and /chat/** to CHAT_SERVICE_URL (default 127.0.0.1:8083), preserving JWT/body/query. Socket.IO still uses direct 8083.
- Verification: post-service 41 passed / 1 unrelated S3 integration skipped; chat-service build and 24 unit tests passed; 28 PostgreSQL/HTTP/socket integration tests passed on isolated schemas, including direct SQL metadata assertion; gateway 23 passed; full Flutter suite 349 passed.
- Local operational setup remains pending user authorization: chat-service/.env and database chat were absent; no secrets generated, no app database migrated, no chat service launched. Asked permission under AGENTS.md section 5.2. Test schemas were removed by the integration suite.

### 2026-11-16 — Local chat PostgreSQL provisioned
- User supplied chat-service/.env and requested missing PostgreSQL tables be added. Initial configured connection failed with 28P01; inspection confirmed both chat_service role and chat database absent.
- Created missing chat_service role using the existing user-provided .env password, and chat database owned by that role. No .env changes or secret generation.
- Ran npm run db:migrate successfully: CreateChat1794528000000 and AddPostAttachment1794787200000 applied. Verified connection with service credentials, conversations/conversation_members/messages columns and indexes, messages.post_attachment jsonb, and pendingMigrations=false.
- Database provisioning is complete. Service process was not started in this step; run npm run start in chat-service (or pnpm start:chat at root).

### 2026-11-16 — IntelliJ chat database visibility
- Confirmed chat and all four tables (conversations, conversation_members, messages, migrations) exist in loccoc-postgres on host port 5433. chat-service .env points to that instance.
- Root cause of missing IDE database: postgres@localhost introspection scope in ignored .idea/dataSources.local.xml selected only @, accounts, posts, users. Added chat to that scope, preserving connection/secrets. Refresh the Database tool window (or reopen project to reload local settings). src/database contains TypeORM source/migrations, not a local database store.

### 2026-11-16 — Chat test conversations for seeded friends
- Verified existing phatran17 and three seed peer accounts/profiles active, with all three friendship edges present; internal service tokens match. No identity or relationship changes needed.
- Docker Engine and local services were off during resumed diagnosis. Started installed Docker Desktop; existing PostgreSQL/Redis/Kafka/Neo4j/media containers recovered. Started Auth/User/Chat plus Spring gateway and post-service from existing configs.
- Added scripts/seed-chat-demo.mjs: local target guard, active profile/account and friendship/block checks, uses production ChatRepository.openDirect. Ran twice: exactly 3 conversations, 6 members, 0 messages; same IDs on rerun. No credentials generated/changed; no automatic messages sent.
- Normal behavior remains create-on-opening-chat via POST /chat/conversations/direct; friendship alone does not create a conversation. Fixtures are explicit test setup only.

- Found an additional live blocker: Spring Java HttpClient default HTTP/2 sends h2c Upgrade; chat Socket.IO/Engine.IO closes unsupported upgrades, producing 502. Direct Java probe reproduced HTTP_2 IOException versus HTTP_1_1 status 401. Set upstream client HTTP_1_1; regression test reproduces upgrade rejection (RED 502 then GREEN), gateway suite 24 passed. Restarted only the gateway process started by this task.
- Live verification after restart: GET gateway /chat/conversations now returns 401 without JWT instead of 502; direct chat health 200. Sending under the user mobile session remains for the user to exercise; no fabricated tokens or messages were created.

### 2026-11-17 — AI preview integrated with photo publishing
- Approved flow: image -> AI edit -> preview/accept -> publish. New authenticated
  post-service endpoint `/posts/photos/enhance` calls existing ai-service multipart
  API. Durable UUID claims prevent reusing a paid attempt; no retry on AI failure.
- Mobile adds two AI filters, explicit 2,000 VND generation action, hold-to-compare,
  cancel/accept and restore-original. Publishing accepted pixels does not call AI.
- Both Gateways allow a separate AI deadline; Spring bounds preview output to 28 MiB.
  PNG export preserves sticker alpha. Additive schema: ai_preview_attempts.
- Existing unrelated chat/reaction edits were preserved. No live Gemini calls and
  no secrets changed. See docs/specs/post-ai-preview.md and ADR-020.

### 2026-11-17 — Camera capture/cancel lifecycle recovery
- User report: home appears frozen after taking a photo then leaving the editor
  without publishing, sometimes after switching tabs.
- Reproduced in native-platform mock tests: repeated start recreates native camera,
  rapid queued transitions open stale sessions, late capture leaks into new session,
  stop reports ready until disposal completes, and screen suspends camera twice.
- CameraSession now coalesces obsolete opens by generation, preserves every required
  teardown on a quick resume, rejects late capture data, and bounds native waits to
  10 seconds per operation. A timed-out disposal stays a barrier to opening another
  camera; timeout is not treated as native cancellation.
- CaptureMomentScreen awaits its single state transition before opening the editor.
  Regression tests include repeated capture/cancel via close and Android Back,
  stuck shutter/disposal and interrupted-capture resume. No post is published.
- Emulator logs inspected: camera open/close and skipped frames, no Dart crash in
  the inspected window. Unit/widget tests prove lifecycle fixes; full emulator
  reproduction of the reported freeze has not been claimed.
- Final verification: 362 Flutter tests passed; scoped flutter analyze reports no
  issues; Android debug APK built successfully (existing firebase_core/KGP future
  compatibility warning only). APK: MobileApp/build/app/outputs/flutter-apk/app-debug.apk.
  Running emulator installation was not replaced; restart/rebuild the app to apply.


## 2026-11-17 — Personal memories calendar

Main Flutter home memories now uses a dark monthly calendar and calendar navigation icon. Only session-owner posts appear; local dates group posts with the newest daily thumbnail and a day sheet for all posts. Independent history controller traverses existing authenticated feed pages, handles stale responses/disposal, retains prior complete history on refresh failure, and supports pull-to-refresh. Both bottom navigation and profile shortcut load memories. No API/dependency changes. See docs/specs/memories-calendar.md and ADR-021. Validation: 12 focused Flutter tests passed; scoped flutter analyze clean. Limitation: refresh reads all accessible feed pages, so large friend feeds increase loading cost. Device visual inspection was not performed.


## 2026-11-17 — Home photo gallery

A lower-left grid button appears after leaving camera page zero in the main home pager. It opens a dark three-column photo gallery with All/Friends/Mine filters, newest creation time first, and a zoomable image/caption view. Back preserves the prior feed page. Gallery uses an independent authenticated paginated snapshot, ignores stale/disposed requests and excludes video rows. Personal calendar remains independent. See photo-gallery spec and ADR-022. Verification: 16 focused tests passed; scoped static analysis clean. Refresh reads all accessible pages, which may take longer for large histories. Not visually checked on a physical device.


## 2026-11-17 — Home author menu and gallery shortcut relocation

Gallery shortcut now occupies the top-left home header position, including camera header; bottom-left shortcut removed. The center All friends button opens a dark rounded menu of actual friends with avatars/names plus All friends and You. Friend list paginates and retries failures. Choosing an author resets pager and filters authorized feed pages by owner ID, skipping empty matching pages. Notifications remain available from profile. Gallery and calendar remain independent. See home-author-filter spec / ADR-023. Verification: 18 focused regression tests plus one new selection integration test passed; six-file analysis clean; review found no concrete issues. Physical-device appearance not inspected.


## 2026-11-18 — Gemini sticker output compatibility

ai-service requests supported JPEG provider output for stickers and converts border-connected chroma green to transparent PNG locally. Post-service API is unchanged. Single provider call, no retries; bounded local processing yields for cancellation. See UC-07 design amendment for quality limitations. Verification uses mocked provider responses only; no additional paid generation.

## 2026-11-18 — Indexed author post pagination

The feed endpoint accepts optional ownerId, checks the current audience on every
page and uses chronological keyset pagination for author views. Existing ranked
feed behavior is unchanged without ownerId. Added the composite moments index
(owner_id, deleted_at, created_at DESC, id DESC), schema/entity definitions and
an idempotent concurrent SQL migration; applied and verified valid in local posts
PostgreSQL. Mobile now requests ten posts for the selected author directly and
loads more near the end of the vertical pager instead of scanning global pages.
See docs/specs/author-post-pagination.md and ADR-024. Verification: 50 backend
tests, 7 feed tests on real PostgreSQL, 6 gateway tests, 375 Flutter tests and
scoped Dart analysis passed; independent review found no actionable issues.
Updated the stale inbox test to start on the profile tab. Deploy backend before
mobile; running apps were not restarted and physical-device UX was not inspected.

### 2026-11-18 — Email registration through Kafka and Brevo

- Added Flutter registration (email/password/confirmation) and email OTP verification with resend countdown, retry/error handling, and email-prefilled return to login. Verification does not create a session; users log in with the verified registration password. Updated both mobile auth API clients and Postman/OpenAPI contracts with registrationId.
- Replaced console OTP delivery with an encrypted PostgreSQL outbox in auth-service, Kafka topic auth.email-otp.v1, and a durable deduplicated email queue in notification-service. Brevo transactional HTTP delivery uses the existing root BREVO_MAIL_API_KEY, discovers the single active verified sender, and retries until OTP expiry. Service-local .env overrides the root fallback; no secrets were changed.
- Registration challenges bind the chosen password hash and pending account to a random registrationId. Atomic Redis rate reservations/OTP consumption and a locked account activation prevent concurrent replay and adoption of an earlier unverified password. Codes expire after 300 seconds, allow five failed attempts, and have a 60-second resend cooldown. Kafka/outbox payloads use authenticated AES-GCM encryption; OTP hashes use a purpose-derived HMAC key in configured services.
- Added append-only auth email-outbox and notification email-jobs migrations. Restart auth-service and notification-service to load the implementation and apply migrations (both local migration flags were already true); rebuild/hot restart Flutter. Existing running services were not restarted, and feature migrations were exercised only in isolated test schemas.
- Verification: common/auth/notification builds passed; auth 82 unit and 25 HTTP tests passed; notification 19 tests passed; gateway 6 unit and 55 HTTP tests passed. Targeted Flutter auth/widget/account regression batches and analyzer passed. Three real-infrastructure integration tests passed through Gateway using PostgreSQL, Redis and Kafka with random schemas, Redis namespaces and Kafka topics, then cleaned their test resources. Covered provider retry, event replay/deduplication, parallel OTP consumption/rate limits, real session token issuance and pending-registration password binding.
- Brevo read-only sender API validated the existing key and an active verified sender. No real OTP email was sent; provider delivery was controlled in tests. Other pre-existing database suites still skip without their dedicated disposable DB settings. See ADR-024 and docs/specs/auth/email-registration.md.

### 2026-11-18 — Restore live OTP email delivery

- Investigated a real pending registration: auth had queued and published the OTP at 10:15:27–10:15:28 Asia/Bangkok, but notification-service was still the process started at 07:57:31 before email delivery was implemented. Its database lacked email_otp_jobs; Brevo initially had no sending events.
- Built and restarted only notification-service on port 8084, preserving secrets and other services. Startup applied the pending email-jobs migration and joined notification-email-otp-v1 on auth.email-otp.v1. The queued job was accepted by Brevo; provider events confirmed Gmail delivery at 10:20:02. The original OTP expired at 10:20:27, so the user should request a new code in the app.
- Added read-only scripts/inspect-email-otp.mjs and an operations note for checking queues/provider delivery with masked addresses and no OTP/password/API key output. Runtime stdout/stderr are under ignored notification-service/logs/email-otp-runtime*.log. Notification-service remains running with email delivery enabled.

### 2026-11-19 — Resolve main merge with author pagination

- Resolved 19 conflicted paths while preserving author cursor pagination, indexed
  lookup, the incoming Moments/search flows, protected media loading and existing
  calendar/gallery navigation. Author pages now also honor incoming active-state
  and visibility rules; global feed follows main's capture-time ordering.
- Kept Python as the unified AI service and ported border-connected chroma-key
  sticker processing to Python, removing obsolete conflicted TypeScript files.
  Retained single-call provider behavior and cancellation; no paid AI calls.
- Gateway routes retain Chat, Moments and AI preview limits. Unified defaults
  route post-service to 8089 and Python AI to 8087. Rebuilt common and gateway.
- Verification: 399 Flutter tests; 114 Python AI tests; 56 Nest gateway HTTP tests;
  26 Spring gateway tests passed. Post-service reports 99 tests, zero failures or
  errors, two external integration tests skipped; final preview/feed/body-limit
  rerun also passed. Scoped mobile analyzer and Python lint checks passed.
- Conflict resolutions are staged; no merge commit or service restart performed.

### 2026-12-14 — Demo 044: 30 additional captioned moments

- Added 30 distinct cached JPEG fixtures through authenticated Gateway `/moments` create/upload APIs for `snap_demo_044`; private visibility, Vietnamese captions numbered `[Test 30/01]`–`[Test 30/30]`, bilingual tags, places and captured dates spanning 15/11–14/12/2026 (+07).
- Album: `2f298b19-4d57-4639-ae29-646c3c2f9e0d`. Gallery grew from 5 to 35; existing moments were preserved. Gateway upload rate limits were respected using Retry-After.
- Verified pagination, 30 unique IDs/images, exact captions/tags and authenticated PNG reads for all additions. Final indexing status: 30/30 ready. Hybrid searches for `mèo` and `cà phê` returned HTTP 200, with matching subjects occupying the first three results. This is a smoke check, not a search relevance benchmark.
- Local resumable upload script and manifest: `logs/seed-demo-044-30.mjs`, `logs/demo-044-batch-30/manifest.json`; no credentials or tokens included in these artifacts. Reuses existing local fixture files; does not create accounts or change secrets/configuration.

### 2026-12-14 — Demo 044 search across 50 moments

- Extended the same private test album with 20 captioned photos. The gallery contains 55 moments. Verified 50 distinct PNGs and their metadata through Gateway. The earlier 30-item seed script assumes an album size of 30 and should not be used to verify this expanded album.
- After restart the normal Gemini daily budget was exhausted. The 30 earlier images were ready and 20 new images had failed indexing. All 82 album searches fell back to metadata. Among 36 positive queries per language, the first result was relevant for 19 Vietnamese and 15 English queries. Each language returned an empty list for four of five absent subjects. Local CLIP rankings are a separate comparison.
- See `docs/reports/2026-12-14-demo-044-search-50.md` and the local image viewer in `logs/demo50/results.html`. Recheck indexing before measuring live hybrid performance.

### 2026-12-16 — Recommendation refresh queue

- UserService can claim up to 20 consecutive batches within a one-second window per refresh tick. Each worker waits for all three jobs to settle before taking more work.
- In four isolated bursts of 50 concurrent cache misses, 200/200 opens received a page within the mobile retry schedule, up from 77/200. Redis observation p95 fell from 34.53–37.25 s to 2.08–6.36 s. See the `docs/reports/2026-12-16-discovery-queue.md`.

### 2027-01-02 — Mobile redesign (loccoc-redesign.pen)

- Whole Flutter app restyled to the pen.dev design `loccoc-redesign.pen` (screens 01–143, light and dark) on branch `feat/mobile-redesign`, one commit per area: foundation, auth, feed, comments, gallery/editor/AI, memories, profile, subscription, settings, friends, public profile, notifications/chat, moments, demo/dev tools.
- Foundation: `LcTokens` light/dark palette and `LcType` scale (`lib/core/theme/lc_tokens.dart`), shared widgets in `lib/core/widgets/lc_widgets.dart` (buttons, top bar, notices, list cards, empty states, confirm sheets, pinned footer), Phosphor icons from a local font (`lib/core/theme/phosphor_icons.dart`) because `phosphor_flutter` does not build on Flutter 3.47. Theme choice (light/dark/system) persists from Settings. See ADR-032.
- Behaviour changes that go with the design: block/unfriend/unblock and delete/logout confirmations are bottom sheets (`social_confirm.dart`, `showLcConfirmSheet`); notifications accept or decline friend requests inline and open a direct chat for accepted ones; the friends tab pins its filter pills; demo sessions show a "Đang dùng thử" banner with Đăng ký.
- No API, gateway or backend changes. Verification: `flutter analyze` clean and 430/430 Flutter tests pass after every area; screens checked against the design through rendered previews.
