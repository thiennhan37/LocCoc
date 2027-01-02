SET @subscription_schedule_index_exists = (
    SELECT COUNT(*)
    FROM INFORMATION_SCHEMA.STATISTICS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = 'user_subscriptions'
      AND INDEX_NAME = 'idx_subscription_status_start_date'
);

SET @subscription_schedule_index_sql = IF(
    @subscription_schedule_index_exists = 0,
    'CREATE INDEX idx_subscription_status_start_date ON user_subscriptions (status, start_date)',
    'SELECT 1'
);

PREPARE subscription_schedule_index_statement FROM @subscription_schedule_index_sql;
EXECUTE subscription_schedule_index_statement;
DEALLOCATE PREPARE subscription_schedule_index_statement;
