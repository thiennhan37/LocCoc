package com.loccoc.payment.repository;

import com.loccoc.payment.model.entity.PaymentCheckoutAttempt;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.Optional;

@Repository
public interface PaymentCheckoutAttemptRepository extends JpaRepository<PaymentCheckoutAttempt, Long> {
    Optional<PaymentCheckoutAttempt> findByUserIdAndIdempotencyKey(String userId, String idempotencyKey);
}
