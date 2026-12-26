package com.loccoc.admin.repository;

import com.loccoc.admin.model.entity.UserSubscription;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;
import java.math.BigDecimal;

@Repository
public interface UserSubscriptionRepository extends JpaRepository<UserSubscription, Long> {

    List<UserSubscription> findByUserIdOrderByCreatedAtDesc(String userId);

    Optional<UserSubscription> findFirstByUserIdAndStatusOrderByCreatedAtDesc(String userId, String status);

    Optional<UserSubscription> findByPaymentSubscriptionId(Long paymentSubscriptionId);

    List<UserSubscription> findByUserIdAndStatus(String userId, String status);

    Page<UserSubscription> findByStatus(String status, Pageable pageable);

    Page<UserSubscription> findByTierCode(String tierCode, Pageable pageable);

    Page<UserSubscription> findByStatusAndTierCode(String status, String tierCode, Pageable pageable);

    long countByStatusAndEndDateAfter(String status, LocalDateTime now);

    @Query("""
            SELECT COUNT(s)
            FROM UserSubscription s
            JOIN s.tier t
            WHERE s.status = 'ACTIVE'
              AND s.endDate > :now
              AND t.price > 0
              AND UPPER(t.code) <> 'FREE'
            """)
    long countCurrentActivePaidSubscriptions(@Param("now") LocalDateTime now);

    @Query("""
            SELECT COALESCE(SUM(t.price * 30 / t.durationDays), 0)
            FROM UserSubscription s
            JOIN s.tier t
            WHERE s.status = 'ACTIVE'
              AND s.endDate > :now
              AND t.isActive = true
              AND t.price > 0
              AND t.durationDays > 0
              AND UPPER(t.code) <> 'FREE'
            """)
    BigDecimal sumMonthlyRevenueFromCurrentPaidSubscriptions(@Param("now") LocalDateTime now);

    @Query("""
            SELECT s.tier.code, s.tier.name, s.tier.price, COUNT(s)
            FROM UserSubscription s
            WHERE s.status = 'ACTIVE' AND s.endDate > :now
            GROUP BY s.tier.id, s.tier.code, s.tier.name, s.tier.price
            """)
    List<Object[]> countActiveSubscriptionsGroupedByTier(@Param("now") LocalDateTime now);
}
