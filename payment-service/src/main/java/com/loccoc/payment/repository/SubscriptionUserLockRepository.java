package com.loccoc.payment.repository;

import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

@Repository
@RequiredArgsConstructor
public class SubscriptionUserLockRepository {

    private final JdbcTemplate jdbcTemplate;

    @Transactional(propagation = Propagation.MANDATORY)
    public void lockUser(String userId) {
        jdbcTemplate.update(
                "INSERT IGNORE INTO subscription_user_locks (user_id) VALUES (?)",
                userId
        );
        jdbcTemplate.queryForObject(
                "SELECT user_id FROM subscription_user_locks WHERE user_id = ? FOR UPDATE",
                String.class,
                userId
        );
    }
}
