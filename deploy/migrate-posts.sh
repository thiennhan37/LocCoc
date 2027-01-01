#!/bin/sh
# Tạo và nâng cấp database của post-service. Mỗi file SQL chỉ chạy đúng một lần; tên các file đã
# chạy được ghi trong bảng deploy_migrations.
set -eu
cd /sql
psql -v ON_ERROR_STOP=1 -qc 'CREATE TABLE IF NOT EXISTS deploy_migrations (
  name TEXT PRIMARY KEY, applied_at TIMESTAMPTZ NOT NULL DEFAULT now())'
# Tên có số nhỏ (002, 003...) xếp trước tên theo ngày (2026...), đúng thứ tự cần chạy.
for file in schema-postgresql.sql migrations/*.sql; do
  done=$(psql -v ON_ERROR_STOP=1 -Atc "SELECT count(*) FROM deploy_migrations WHERE name = '$file'")
  if [ "$done" = 0 ]; then
    echo "Applying $file"
    psql -v ON_ERROR_STOP=1 -q -f "$file"
    psql -v ON_ERROR_STOP=1 -qc "INSERT INTO deploy_migrations(name) VALUES ('$file')"
  fi
done
echo 'Post database is up to date.'
