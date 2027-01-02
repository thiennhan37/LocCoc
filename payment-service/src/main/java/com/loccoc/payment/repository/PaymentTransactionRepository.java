package com.loccoc.payment.repository;

import com.loccoc.payment.model.entity.PaymentTransaction;
import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.stereotype.Repository;

import java.util.Optional;

@Repository
public interface PaymentTransactionRepository extends JpaRepository<PaymentTransaction, Long> {
    Optional<PaymentTransaction> findByOrderCode(Long orderCode);

    @Query("select tx.userId from PaymentTransaction tx where tx.orderCode = :orderCode")
    Optional<String> findOwner(Long orderCode);

    Optional<PaymentTransaction> findFirstByUserIdOrderByIdDesc(String userId);
    Optional<PaymentTransaction> findFirstByUserIdAndStatusOrderByIdDesc(String userId, String status);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select tx from PaymentTransaction tx where tx.orderCode = :orderCode")
    Optional<PaymentTransaction> lockOrder(Long orderCode);
}
