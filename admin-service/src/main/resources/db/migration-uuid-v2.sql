-- Migration script for admin_db: converts legacy BIGINT identity columns to VARCHAR UUID/ID columns
-- Safe to run on an existing admin_db created before UUID alignment.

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
    `tier_id` BIGINT NOT NULL,
    `status` VARCHAR(30) NOT NULL,
    `start_date` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `end_date` TIMESTAMP NOT NULL,
    `auto_renew` BOOLEAN NOT NULL DEFAULT FALSE,
    `updated_by_admin_id` VARCHAR(36) NULL,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT `fk_admin_sub_tier` FOREIGN KEY (`tier_id`) REFERENCES `tiers`(`id`),
    INDEX `idx_admin_sub_user_status` (`user_id`, `status`)
);

ALTER TABLE `user_subscriptions`
    MODIFY COLUMN `user_id` VARCHAR(36) NOT NULL,
    MODIFY COLUMN `updated_by_admin_id` VARCHAR(36) NULL;

ALTER TABLE `audit_logs`
    MODIFY COLUMN `admin_id` VARCHAR(36) NOT NULL,
    MODIFY COLUMN `target_user_id` VARCHAR(36) NULL;

ALTER TABLE `system_reports`
    MODIFY COLUMN `reporter_id` VARCHAR(64) NOT NULL,
    MODIFY COLUMN `target_id` VARCHAR(64) NOT NULL,
    MODIFY COLUMN `resolved_by_admin_id` VARCHAR(36) NULL;
