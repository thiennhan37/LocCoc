package com.loccoc.payment.service;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import lombok.RequiredArgsConstructor;

@Component
@RequiredArgsConstructor
class BillingAccountLock {
    private final JdbcTemplate jdbc;

    // The upsert holds the account's row lock until the surrounding transaction ends.
    void acquire(String accountId) {
        jdbc.update("INSERT INTO billing_accounts (account_id) VALUES (?) ON DUPLICATE KEY UPDATE account_id = account_id", accountId);
    }
}
