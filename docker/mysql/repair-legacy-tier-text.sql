-- Run against payment_db or admin_db after the tiers table exists.
-- The old bootstrap let MySQL interpret UTF-8 literals as latin1.
-- Match only the exact corrupted defaults so custom catalog text is preserved.
SET NAMES utf8mb4;

UPDATE tiers AS tier
JOIN (
    SELECT 'FREE' AS code, 'Gói Miễn Phí' AS name, 'Gói mặc định cho người dùng mới' AS description
    UNION ALL SELECT 'PRO', 'Gói Pro', 'Nâng cao hạn mức và tính năng đặc quyền'
    UNION ALL SELECT 'VIP', 'Gói VIP', 'Không giới hạn tính năng và ưu tiên hỗ trợ 24/7'
) AS seed ON seed.code = tier.code
SET tier.name = CASE
        WHEN CAST(tier.name AS BINARY) = CAST(CONVERT(CONVERT(CAST(seed.name AS BINARY) USING latin1) USING utf8mb4) AS BINARY)
            THEN seed.name ELSE tier.name END,
    tier.description = CASE
        WHEN CAST(tier.description AS BINARY) = CAST(CONVERT(CONVERT(CAST(seed.description AS BINARY) USING latin1) USING utf8mb4) AS BINARY)
            THEN seed.description ELSE tier.description END;
