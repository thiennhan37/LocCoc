package com.loccoc.payment.repository;

import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

@Repository
@RequiredArgsConstructor
public class PaymentCheckoutUserLockRepository {

    private final JdbcTemplate jdbcTemplate;

    @Transactional(propagation = Propagation.MANDATORY)
    public void lockUser(String userId) {
        jdbcTemplate.update(
                "INSERT IGNORE INTO payment_checkout_user_locks (user_id) VALUES (?)",
                userId
        );
        jdbcTemplate.queryForObject(
                "SELECT user_id FROM payment_checkout_user_locks WHERE user_id = ? FOR UPDATE",
                String.class,
                userId
        );
    }
}
