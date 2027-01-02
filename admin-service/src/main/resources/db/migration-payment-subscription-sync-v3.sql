-- Adds the Payment-owned subscription reference used by the Admin analytics read model.
USE `admin_db`;

ALTER TABLE `user_subscriptions`
    ADD COLUMN `payment_subscription_id` BIGINT NULL,
    ADD UNIQUE INDEX `uk_admin_sub_payment_id` (`payment_subscription_id`);
