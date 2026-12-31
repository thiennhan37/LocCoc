# Chat Service

Chat văn bản 1–1 giữa hai tài khoản thật đã là bạn bè. Tin nhắn lưu trong PostgreSQL riêng; REST gửi tin và Socket.IO phát cập nhật sau commit. Không có danh tính demo, chat nhóm, upload file/voice, push khi app đóng hoặc hỗ trợ nhiều replica trong bản này.

## Chạy

Từ root, tạo `.env` từ [mẫu Compose](../.env.example) và `chat-service/.env` từ [mẫu service](./.env.example) nếu chưa có file; không ghi đè file đang dùng. Điền `CHAT_DB_NAME=chat` và cùng một `CHAT_DB_PASSWORD` trong cả hai file. `INTERNAL_SERVICE_TOKEN` trong `chat-service/.env` phải giống token nội bộ của Auth Service. Không gửi token nội bộ tới mobile. File môi trường của Chat luôn được đọc theo thư mục Chat Service, không phụ thuộc current working directory.

Database mặc định `chat`, role `chat_service`, PostgreSQL host `127.0.0.1:5433`. Nếu đổi `POSTGRES_HOST_PORT` ở root, đổi `DB_PORT` trong `chat-service/.env` cho khớp. Không cần tự chạy SQL `CREATE ROLE`/`CREATE DATABASE`:

- **Clone mới, volume PostgreSQL mới:** sau khi điền `.env` gốc, `docker compose up -d db` gọi `docker/postgres/init-databases.sh` để tạo role/database chat nếu `CHAT_DB_PASSWORD` không rỗng.
- **Volume đã có:** script init không tự chạy lại. Sau khi điền `.env` gốc, chạy `docker compose up -d db` để cập nhật môi trường container, chờ database sẵn sàng rồi gọi `docker/postgres/init-chat-database.sh` như dưới đây.

PowerShell, chạy tại root repository sau khi đã điền hai file `.env`:

```powershell
docker compose up -d db
docker compose exec -T db pg_isready -U postgres -d postgres
# Chạy bước tiếp theo khi pg_isready báo "accepting connections".
Get-Content -Raw docker/postgres/init-chat-database.sh | docker compose exec -T db sh -s
```

Helper lấy `CHAT_DB_NAME` và `CHAT_DB_PASSWORD` từ môi trường container do Compose nạp từ `.env` gốc, không cần gõ mật khẩu trong lệnh. Với Bash:

```sh
docker compose up -d db
docker compose exec -T db pg_isready -U postgres -d postgres
docker compose exec -T db sh -s < docker/postgres/init-chat-database.sh
```

Nếu cần truyền biến trực tiếp thay vì dùng `.env` gốc, helper cũng hỗ trợ:

```sh
# Đặt password bằng giá trị giống trong chat-service/.env.
export CHAT_DB_PASSWORD='your-local-chat-db-password'
docker compose up -d db redis kafka
docker compose exec -T -e CHAT_DB_PASSWORD -e CHAT_DB_NAME=chat db sh -s \
  < docker/postgres/init-chat-database.sh
unset CHAT_DB_PASSWORD
```

Helper chỉ tạo role/database chưa tồn tại; không đổi password của role đã có. Nếu role đã tồn tại, dùng đúng credential hiện tại. Không chạy `down -v` để thêm database.

```sh
pnpm install --frozen-lockfile
pnpm db:migrate:chat
pnpm dev:chat
```

Migration chỉ apply phần pending, `synchronize: false`. Lệnh `dev:chat` watch TypeScript; `pnpm start:chat` build rồi chạy một lần. Chat cần Auth và User Service đang hoạt động để xác thực/kiểm tra quan hệ; REST public qua Nest gateway:

```sh
# Các terminal khác, tại root:
pnpm dev:auth
pnpm dev:user
pnpm dev:gateway
```

Gateway mặc định `CHAT_SERVICE_URL=http://127.0.0.1:8083`. Các URL nội bộ ở `chat-service/.env` phải trỏ đúng Auth (8000), User (8081) và Post (8082). Health trực tiếp:

```sh
curl --fail http://127.0.0.1:8083/health
```

## Hợp đồng

Import [openapi.yaml](./openapi.yaml) vào Bruno, dùng Bearer `accessToken` thật cho tất cả `/chat/*`. Dùng gateway `http://localhost:8080` hoặc service trực tiếp `http://localhost:8083`; cả hai đều kiểm tra xác thực. Health của chat chỉ ở service trực tiếp.

| Method | Endpoint | Body / query |
| --- | --- | --- |
| POST | `/chat/conversations/direct` | `{ "peerId": "UUID của bạn bè" }` |
| GET | `/chat/conversations` | `limit` mặc định 20/max 50, `cursor` |
| GET | `/chat/conversations/:id` | Lấy detail và cả hai read cursor |
| GET | `/chat/conversations/:id/messages` | `limit` mặc định 25/max 100; `before` hoặc `after` |
| POST | `/chat/conversations/:id/messages` | `{ "clientMessageId": "UUID mới", "text": "Xin chào" }` |
| PATCH | `/chat/conversations/:id/read` | `{ "sequence": "1" }` |

Gửi/mở conversation trả 200 kể cả retry hợp lệ. Giữ nguyên clientMessageId và nội dung khi retry. UUID đã dùng với nội dung/conversation khác trả 409. Sequence luôn là chuỗi số, không phải số JavaScript. Tin nhắn 1–2000 Unicode code point sau trim; không nhận `senderId` từ client.

Sau block/unfriend, các thao tác và delivery mới bị chặn khi kiểm tra tiếp theo; participant vẫn được xem lịch sử, peer profile trả null và `canInteract: false`. Không hứa cập nhật UI tức thời khi màn hình idle.

## Socket

Socket kết nối trực tiếp origin port 8083, namespace `/chat`, Engine.IO path `/socket.io`, transport WebSocket. Handshake `auth: { accessToken: '<JWT thô, không kèm Bearer>' }`. Proxy HTTP `fetch` của gateway không hỗ trợ WebSocket upgrade.

Các event nhận: `message:new {message}`, `conversation:updated {conversationId}`, `typing:updated {conversationId,accountId,isTyping}`, `conversation:read {conversationId,accountId,sequence}`, `chat:error {code,message}`. Chỉ event gửi từ client là `typing:update {conversationId,isTyping}`; gửi tin qua REST. `chat:error`/connect_error.data dùng code số 400/401/403/429/503; nội dung lỗi dependency được lược bỏ.

Server xác minh session, participant và quan hệ trước từng event/delivery. Một account tối đa 5 socket; 1 typing update/giây/socket; typing tự hết hạn 3 giây; gửi tối đa 30 lần/phút/account. Bộ đếm RAM reset khi restart, không phải quota phân tán.

Socket có thể bỏ lỡ event. Database là nguồn lịch sử; reconnect/resume phải tải detail (read cursors) và tất cả các trang `messages?after=<sequence>`, hợp nhất theo message ID/clientMessageId. Không suy diễn “đã đọc” chỉ vì socket nhận tin. Tin đã commit vẫn phục hồi được nếu tiến trình dừng trước emit.

## Kiểm thử

```sh
pnpm --filter chat-service build
pnpm --filter chat-service test
pnpm --filter chat-service test:e2e
```

Socket integration dùng hai client thật trên server local. PostgreSQL/HTTP integration chỉ chạy khi có `CHAT_TEST_DB_URL`, dùng schema UUID riêng rồi dọn schema đó. Chỉ trỏ biến này vào database disposable mà bạn chủ động dành cho test, không dùng database dự án:

```sh
CHAT_TEST_DB_URL='postgres://postgres:test-only@127.0.0.1:55483/chat_test' \
  pnpm --filter chat-service test:e2e
```

[Hướng dẫn hai máy ảo](../docs/guides/chat-two-emulators.md) dùng hai Android AVD, có tùy chọn iOS sau khi sửa dependency nền và checklist gửi, offline, retry, read, logout. Realtime được kết nối khi đang ở luồng Tin nhắn; mở lại luồng này sẽ tải lịch sử nếu trước đó ở Home/đóng app.

## Phản hồi bài đăng kèm ảnh

POST messages nhận `postId` UUID tùy chọn cùng `text` và `clientMessageId`. Server gọi `POST_SERVICE_URL` (mặc định `http://127.0.0.1:8082`) với JWT của người gửi để kiểm tra quyền xem và xác nhận chủ bài là người nhận. Client không gửi URL ảnh.

Chạy `pnpm db:migrate:chat` trước khi khởi động bản mới: migration `AddPostAttachment1794787200000` chỉ thêm cột nullable `messages.post_attachment`, giữ nguyên tin cũ. Metadata `{postId, mediaKey}` đi cùng tin nhắn, inbox, lịch sử và event realtime. Ảnh gốc vẫn ở kho của post-service; không tạo bản sao. Ảnh không còn khả dụng thì mobile hiển thị thông báo thay thế và giữ nội dung chữ.

Retry giữ nguyên clientMessageId, text và postId. Một tin đã commit có thể retry dù bài nguồn vừa bị xóa; gửi mới phải xác minh lại. Dùng lại mã tin với postId khác hoặc bỏ ảnh trả 409. Mobile chỉ đính kèm ảnh vào tin đầu tiên gửi từ màn hình bài đăng; mở chat không tự gửi.

## Dữ liệu chat mẫu local

Conversation thông thường được tạo khi mở chat qua `POST /chat/conversations/direct`, không tạo hàng loạt khi kết bạn. Endpoint kiểm tra bạn bè và tái sử dụng conversation nếu đã có.

Nếu đã có các fixture từ `scripts/seed-feed-demo.cjs`, chạy tại root:

```powershell
npm --prefix chat-service run build
node scripts/seed-chat-demo.mjs
```

Script chỉ dùng PostgreSQL local 127.0.0.1:5433, kiểm tra tài khoản active/quan hệ bạn bè/không block rồi tạo ba conversation của phatran17 với seed_minh_an, seed_thao_vy, seed_hoang_nam bằng repository hiện có. Có thể chạy lại, không trùng conversation hoặc member, không chèn tin nhắn hay sửa credentials. Các tài khoản mẫu không tự trả lời; cần một phiên đăng nhập của người nhận để kiểm thử hai chiều.
