-- Thêm thời lượng video cho database Post tạo trước khi có tính năng đăng video.
-- Chạy trên database posts, SAU 002-unified-moments.sql. Chạy lại nhiều lần vẫn an toàn.
ALTER TABLE moments ADD COLUMN IF NOT EXISTS duration_ms INTEGER; -- mili giây, NULL nếu là ảnh
