CREATE TABLE payment_outbox_events (
    event_id VARCHAR(36) NOT NULL PRIMARY KEY,
    topic VARCHAR(249) NOT NULL,
    event_key VARCHAR(249) NOT NULL,
    payload LONGTEXT NOT NULL,
    created_at DATETIME NOT NULL,
    delivered_at DATETIME NULL,
    attempts INT NOT NULL DEFAULT 0,
    INDEX idx_payment_outbox_pending (delivered_at, created_at)
);
