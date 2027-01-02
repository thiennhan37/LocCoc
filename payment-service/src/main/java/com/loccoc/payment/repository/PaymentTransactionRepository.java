package com.loccoc.payment.repository;

import com.loccoc.payment.model.entity.PaymentTransaction;
import jakarta.persistence.LockModeType;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

@Repository
public interface PaymentTransactionRepository extends JpaRepository<PaymentTransaction, Long> {
    Optional<PaymentTransaction> findByOrderCode(Long orderCode);
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select payment from PaymentTransaction payment where payment.orderCode = :orderCode")
    Optional<PaymentTransaction> findByOrderCodeForUpdate(@Param("orderCode") Long orderCode);
    Optional<PaymentTransaction> findByOrderCodeAndUserId(Long orderCode, String userId);
    Optional<PaymentTransaction> findByUserIdAndIdempotencyKey(String userId, String idempotencyKey);
    List<PaymentTransaction> findByUserIdAndStatusOrderByCreatedAtAsc(String userId, String status);
    Page<PaymentTransaction> findByUserId(String userId, Pageable pageable);
    Optional<PaymentTransaction> findFirstByUserIdOrderByIdDesc(String userId);
    Optional<PaymentTransaction> findFirstByUserIdAndStatusOrderByIdDesc(String userId, String status);

    @Query("select payment.userId from PaymentTransaction payment where payment.orderCode = :orderCode")
    Optional<String> findOwner(@Param("orderCode") Long orderCode);

    @Modifying
    @Query("""
            UPDATE PaymentTransaction payment
            SET payment.status = 'FAILED', payment.updatedAt = :updatedAt
            WHERE payment.id = :id
              AND payment.status = 'PENDING'
              AND (
                    (payment.expiresAt IS NOT NULL AND payment.expiresAt <= :now)
                    OR (payment.expiresAt IS NULL AND payment.createdAt <= :legacyCutoff)
              )
            """)
    int failPendingPaymentIfExpired(
            @Param("id") Long id,
            @Param("now") Instant now,
            @Param("legacyCutoff") LocalDateTime legacyCutoff,
            @Param("updatedAt") LocalDateTime updatedAt
    );

    @Modifying
    @Query("""
            UPDATE PaymentTransaction payment
            SET payment.status = 'FAILED', payment.updatedAt = :updatedAt
            WHERE payment.status = 'PENDING'
              AND (
                    (payment.expiresAt IS NOT NULL AND payment.expiresAt <= :now)
                    OR (payment.expiresAt IS NULL AND payment.createdAt <= :legacyCutoff)
              )
            """)
    int failExpiredPendingPayments(
            @Param("now") Instant now,
            @Param("legacyCutoff") LocalDateTime legacyCutoff,
            @Param("updatedAt") LocalDateTime updatedAt
    );

    @Modifying
    @Query("""
            UPDATE PaymentTransaction payment
            SET payment.status = :status, payment.updatedAt = :updatedAt
            WHERE payment.id = :id
              AND payment.status = 'PENDING'
            """)
    int transitionPendingPaymentStatus(
            @Param("id") Long id,
            @Param("status") String status,
            @Param("updatedAt") LocalDateTime updatedAt
    );

    long countByCreatedAtGreaterThanEqualAndCreatedAtLessThan(
            LocalDateTime start,
            LocalDateTime end
    );

    long countByStatusAndCreatedAtGreaterThanEqualAndCreatedAtLessThan(
            String status,
            LocalDateTime start,
            LocalDateTime end
    );

    @Query("""
            SELECT COALESCE(SUM(payment.amount), 0)
            FROM PaymentTransaction payment
            WHERE payment.status = 'SUCCESS'
              AND payment.updatedAt >= :start
              AND payment.updatedAt < :end
            """)
    BigDecimal sumSuccessfulAmountUpdatedBetween(
            @Param("start") LocalDateTime start,
            @Param("end") LocalDateTime end
    );

    @Query("""
            SELECT YEAR(payment.updatedAt), MONTH(payment.updatedAt), DAY(payment.updatedAt),
                   SUM(payment.amount), COUNT(payment)
            FROM PaymentTransaction payment
            WHERE payment.status = 'SUCCESS'
              AND payment.updatedAt >= :start
              AND payment.updatedAt < :end
            GROUP BY YEAR(payment.updatedAt), MONTH(payment.updatedAt), DAY(payment.updatedAt)
            ORDER BY YEAR(payment.updatedAt), MONTH(payment.updatedAt), DAY(payment.updatedAt)
            """)
    List<Object[]> sumSuccessfulRevenueByUpdatedDay(
            @Param("start") LocalDateTime start,
            @Param("end") LocalDateTime end
    );
}
