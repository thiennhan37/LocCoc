#!/bin/sh
# Sao lưu toàn bộ PostgreSQL vào thư mục backups/, chạy từ thư mục gốc của repo:
#   sh deploy/backup.sh
set -eu
umask 077
mkdir -p backups
file="backups/loccoc-$(date +%Y%m%d-%H%M%S).sql"
docker compose -f compose.prod.yaml --env-file deploy/.env exec -T db pg_dumpall -U postgres > "$file"
gzip "$file"
echo "Saved $file.gz"
