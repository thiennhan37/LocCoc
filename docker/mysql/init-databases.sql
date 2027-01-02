-- MySQL Init Script for LocCoc Admin & Payment Services
SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS `admin_db` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE DATABASE IF NOT EXISTS `payment_db` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- Use payment_db for core schema setup
USE `payment_db`;

CREATE TABLE IF NOT EXISTS `tiers` (
    `id` BIGINT AUTO_INCREMENT PRIMARY KEY,
    `code` VARCHAR(50) NOT NULL UNIQUE,
    `name` VARCHAR(100) NOT NULL,
    `description` TEXT,
    `price` DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    `duration_days` INT NOT NULL DEFAULT 30,
    `limits_json` JSON NULL,
    `features_json` JSON NULL,
    `is_active` BOOLEAN NOT NULL DEFAULT TRUE,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS `user_subscriptions` (
    `id` BIGINT AUTO_INCREMENT PRIMARY KEY,
    `user_id` VARCHAR(36) NOT NULL,
    `admin_subscription_id` BIGINT NULL UNIQUE,
    `tier_id` BIGINT NOT NULL,
    `status` VARCHAR(30) NOT NULL,
    `start_date` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `end_date` TIMESTAMP NOT NULL,
    `auto_renew` BOOLEAN NOT NULL DEFAULT FALSE,
    `updated_by_admin_id` VARCHAR(36) NULL,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT `fk_sub_tier` FOREIGN KEY (`tier_id`) REFERENCES `tiers`(`id`),
    INDEX `idx_user_status` (`user_id`, `status`),
    INDEX `idx_subscription_status_end_date` (`status`, `end_date`),
    INDEX `idx_subscription_status_start_date` (`status`, `start_date`)
);

CREATE TABLE IF NOT EXISTS `subscription_user_locks` (
    `user_id` VARCHAR(36) NOT NULL PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS `payment_checkout_user_locks` (
    `user_id` VARCHAR(36) NOT NULL PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS `billing_accounts` (
    `account_id` VARCHAR(36) PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS `payment_transactions` (
    `id` BIGINT AUTO_INCREMENT PRIMARY KEY,
    `order_code` BIGINT NOT NULL UNIQUE,
    `user_id` VARCHAR(36) NOT NULL,
    `idempotency_key` VARCHAR(100) NULL,
    `tier_id` BIGINT NOT NULL,
    `amount` DECIMAL(12, 2) NOT NULL,
    `provider` VARCHAR(30) NOT NULL DEFAULT 'PAYOS',
    `payment_reference` VARCHAR(100) NULL,
    `payment_link_id` VARCHAR(100) NULL,
    `checkout_url` VARCHAR(1000) NULL,
    `qr_code` TEXT NULL,
    `duration_days` INT NULL,
    `status` VARCHAR(30) NOT NULL,
    `expires_at` TIMESTAMP NULL,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY `uk_payment_user_idempotency` (`user_id`, `idempotency_key`),
    INDEX `idx_user_id` (`user_id`),
    INDEX `idx_payment_user_created_at` (`user_id`, `created_at`),
    INDEX `idx_payment_status_expires_at` (`status`, `expires_at`)
);

CREATE TABLE IF NOT EXISTS `payment_checkout_attempts` (
    `id` BIGINT AUTO_INCREMENT PRIMARY KEY,
    `user_id` VARCHAR(36) NOT NULL,
    `idempotency_key` VARCHAR(100) NOT NULL,
    `transaction_id` BIGINT NOT NULL,
    UNIQUE KEY `uk_payment_checkout_attempt_user_key` (`user_id`, `idempotency_key`),
    INDEX `idx_payment_checkout_attempt_transaction` (`transaction_id`)
);

CREATE TABLE IF NOT EXISTS `payment_outbox_events` (
    `event_id` VARCHAR(36) NOT NULL PRIMARY KEY,
    `topic` VARCHAR(249) NOT NULL,
    `event_key` VARCHAR(249) NOT NULL,
    `payload` LONGTEXT NOT NULL,
    `created_at` TIMESTAMP NOT NULL,
    `delivered_at` TIMESTAMP NULL,
    `attempts` INT NOT NULL,
    INDEX `idx_payment_outbox_delivery` (`delivered_at`, `created_at`)
);

CREATE TABLE IF NOT EXISTS `payment_order_code_sequence` (
    `id` BIGINT AUTO_INCREMENT PRIMARY KEY,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

INSERT IGNORE INTO `payment_order_code_sequence` (`id`)
SELECT seed.max_order_code
FROM (SELECT COALESCE(MAX(`order_code`), 0) AS max_order_code FROM `payment_transactions`) seed
WHERE seed.max_order_code > 0;

CREATE TABLE IF NOT EXISTS `subscription_cycles` (
    `id` BIGINT AUTO_INCREMENT PRIMARY KEY,
    `subscription_id` BIGINT NOT NULL,
    `order_code` BIGINT NOT NULL UNIQUE,
    `tier_id` BIGINT NOT NULL,
    `amount` DECIMAL(12, 2) NOT NULL,
    `cycle_start` TIMESTAMP NOT NULL,
    `cycle_end` TIMESTAMP NOT NULL,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT `fk_cycle_subscription` FOREIGN KEY (`subscription_id`) REFERENCES `user_subscriptions`(`id`),
    CONSTRAINT `fk_cycle_order` FOREIGN KEY (`order_code`) REFERENCES `payment_transactions`(`order_code`),
    CONSTRAINT `fk_cycle_tier` FOREIGN KEY (`tier_id`) REFERENCES `tiers`(`id`),
    INDEX `idx_cycle_subscription_start` (`subscription_id`, `cycle_start`)
);

-- Use admin_db for admin catalog, subscription records, audit logs and reports
USE `admin_db`;

CREATE TABLE IF NOT EXISTS `tiers` (
    `id` BIGINT AUTO_INCREMENT PRIMARY KEY,
    `code` VARCHAR(50) NOT NULL UNIQUE,
    `name` VARCHAR(100) NOT NULL,
    `description` TEXT,
    `price` DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    `duration_days` INT NOT NULL DEFAULT 30,
    `limits_json` JSON NULL,
    `features_json` JSON NULL,
    `is_active` BOOLEAN NOT NULL DEFAULT TRUE,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS `user_subscriptions` (
    `id` BIGINT AUTO_INCREMENT PRIMARY KEY,
    `user_id` VARCHAR(36) NOT NULL,
    `payment_subscription_id` BIGINT NULL,
    `tier_id` BIGINT NOT NULL,
    `status` VARCHAR(30) NOT NULL,
    `start_date` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `end_date` TIMESTAMP NOT NULL,
    `auto_renew` BOOLEAN NOT NULL DEFAULT FALSE,
    `updated_by_admin_id` VARCHAR(36) NULL,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT `fk_admin_sub_tier` FOREIGN KEY (`tier_id`) REFERENCES `tiers`(`id`),
    INDEX `idx_admin_user_status` (`user_id`, `status`),
    UNIQUE INDEX `uk_admin_sub_payment_id` (`payment_subscription_id`)
);

CREATE TABLE IF NOT EXISTS `audit_logs` (
    `id` BIGINT AUTO_INCREMENT PRIMARY KEY,
    `admin_id` VARCHAR(36) NOT NULL,
    `action` VARCHAR(50) NOT NULL,
    `target_user_id` VARCHAR(36) NULL,
    `details_json` JSON NULL,
    `ip_address` VARCHAR(45) NULL,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX `idx_admin_action` (`admin_id`, `action`)
);

CREATE TABLE IF NOT EXISTS `system_reports` (
    `id` BIGINT AUTO_INCREMENT PRIMARY KEY,
    `reporter_id` VARCHAR(36) NOT NULL,
    `target_type` VARCHAR(50) NOT NULL,
    `target_id` VARCHAR(64) NOT NULL,
    `reason` VARCHAR(255) NOT NULL,
    `description` TEXT NULL,
    `status` VARCHAR(30) NOT NULL DEFAULT 'PENDING',
    `action_taken` VARCHAR(50) NULL,
    `resolved_by_admin_id` VARCHAR(36) NULL,
    `admin_note` VARCHAR(500) NULL,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX `idx_report_status` (`status`),
    INDEX `idx_report_target` (`target_type`, `target_id`)
);

-- Seed initial tiers in payment_db and admin_db
USE `payment_db`;
INSERT INTO `tiers` (`id`, `code`, `name`, `description`, `price`, `duration_days`, `is_active`)
VALUES 
(1, 'FREE', 'Gói Miễn Phí', 'Gói mặc định cho người dùng mới', 0.00, 3650, TRUE),
(2, 'PRO', 'Gói Pro', 'Nâng cao hạn mức và tính năng đặc quyền', 49000.00, 30, TRUE),
(3, 'VIP', 'Gói VIP', 'Không giới hạn tính năng và ưu tiên hỗ trợ 24/7', 89000.00, 30, TRUE)
ON DUPLICATE KEY UPDATE
    `price` = VALUES(`price`),
    `duration_days` = VALUES(`duration_days`),
    `is_active` = VALUES(`is_active`);

USE `admin_db`;
INSERT INTO `tiers` (`id`, `code`, `name`, `description`, `price`, `duration_days`, `is_active`)
VALUES 
(1, 'FREE', 'Gói Miễn Phí', 'Gói mặc định cho người dùng mới', 0.00, 3650, TRUE),
(2, 'PRO', 'Gói Pro', 'Nâng cao hạn mức và tính năng đặc quyền', 49000.00, 30, TRUE),
(3, 'VIP', 'Gói VIP', 'Không giới hạn tính năng và ưu tiên hỗ trợ 24/7', 89000.00, 30, TRUE)
ON DUPLICATE KEY UPDATE
    `price` = VALUES(`price`),
    `duration_days` = VALUES(`duration_days`),
    `is_active` = VALUES(`is_active`);


