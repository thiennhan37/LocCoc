package com.loccoc.payment.repository;

import com.loccoc.payment.model.entity.PaymentTransaction;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface PaymentTransactionRepository extends JpaRepository<PaymentTransaction, Long> {
    Optional<PaymentTransaction> findByOrderCode(Long orderCode);
    Optional<PaymentTransaction> findByOrderCodeAndUserId(Long orderCode, String userId);
    Optional<PaymentTransaction> findByUserIdAndIdempotencyKey(String userId, String idempotencyKey);
    Page<PaymentTransaction> findByUserId(String userId, Pageable pageable);
}
