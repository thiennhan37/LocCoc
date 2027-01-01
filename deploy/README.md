# Deploy LocCoc lên một máy chủ (AWS EC2)

Toàn bộ hệ thống chạy bằng Docker Compose trên một máy. Chỉ Caddy mở cổng ra Internet và tự cấp HTTPS.

| Địa chỉ | Dùng cho |
| --- | --- |
| `https://api.<ten-mien>` | API của app (api-gateway-spring) |
| `https://chat.<ten-mien>` | Tin nhắn thời gian thực (Socket.IO) |
| `https://media.<ten-mien>` | Ảnh đại diện, ảnh bìa |

## 1. Máy chủ

- EC2 `m7i-flex.large` (8 GB RAM), Ubuntu 24.04, ổ đĩa gp3 40 GB, gắn Elastic IP.
- Security Group: cổng 22 chỉ cho IP của bạn; cổng 80 và 443 cho mọi người. Không mở cổng khác.
- Trỏ ba tên miền ở trên về Elastic IP. Với DuckDNS chỉ cần tạo `<ten>.duckdns.org`; các tên con `api.`, `chat.`, `media.` tự trỏ theo.

Cài đặt trên máy chủ:

```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker ubuntu
sudo fallocate -l 4G /swapfile && sudo chmod 600 /swapfile
sudo mkswap /swapfile && sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
exit   # đăng nhập lại để quyền docker có hiệu lực
```

## 2. Tạo cấu hình (trên máy cá nhân)

```powershell
node deploy/create-env.mjs <ten-mien> <email>
```

Lệnh sinh mới mọi mật khẩu, token và khóa JWT, chép khóa Brevo, Google và Firebase đang có, rồi ghi vào `deploy/.env` và `deploy/secrets/`. Git bỏ qua cả hai. Hãy giữ một bản ở nơi an toàn.

## 3. Đưa lên máy chủ

```bash
# trên máy chủ
git clone -b <nhanh> https://github.com/thiennhan37/LocCoc.git
```

```powershell
# trên máy cá nhân, tại thư mục gốc của repo
scp -i <khoa.pem> -r deploy/.env deploy/secrets ubuntu@<IP>:LocCoc/deploy/
```

## 4. Chạy

```bash
cd LocCoc
docker compose -f compose.prod.yaml --env-file deploy/.env up -d --build
docker compose -f compose.prod.yaml --env-file deploy/.env ps -a
curl https://api.<ten-mien>/health
```

Lần đầu build mất khá lâu. `post-migrate` và `storage-init` chỉ chạy một lần nên trạng thái `Exited (0)` là đúng. Xem lỗi: thêm `logs --tail 50 <ten-service>` vào sau `deploy/.env`.

Cập nhật phiên bản mới: `git pull` rồi chạy lại lệnh `up -d --build`. Migration mới được áp dụng tự động.

## 5. App mobile

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://api.<ten-mien> --dart-define=CHAT_SOCKET_URL=https://chat.<ten-mien>
```

## Tính năng tùy chọn

Sửa `deploy/.env` rồi chạy lại lệnh `up`. Mỗi mục cần thêm RAM.

| Tính năng | Cần đặt |
| --- | --- |
| Gợi ý kết bạn (Neo4j) | `COMPOSE_PROFILES=discovery`, `DISCOVERY_ENABLED=true` |
| Sửa ảnh và tìm ảnh bằng AI | `COMPOSE_PROFILES=ai`, cờ `IMAGE_ENHANCEMENT_ENABLED` hoặc `SEMANTIC_SEARCH_ENABLED`, khóa và hạn mức `GEMINI_*`. **Gemini có thể tính phí.** |

Bật cả hai: `COMPOSE_PROFILES=ai,discovery`.

Giới hạn hiện tại: bản deploy chưa có mô hình kiểm duyệt bình luận, nên bình luận mới chỉ người viết nhìn thấy. `admin-service`, `payment-service` và `admin-dashboard` chưa nằm trong bản này.

## Sao lưu

```bash
sh deploy/backup.sh   # tạo backups/loccoc-<thoi-gian>.sql.gz
```

Lệnh này chỉ sao lưu database, chưa gồm ảnh. Hãy tải bản sao về máy cá nhân. **Không chạy `docker compose down -v`**: `-v` xóa toàn bộ dữ liệu.
