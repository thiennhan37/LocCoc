package com.loccoc.payment.repository;

import com.loccoc.payment.model.entity.UserSubscription;
import jakarta.persistence.LockModeType;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

@Repository
public interface UserSubscriptionRepository extends JpaRepository<UserSubscription, Long> {
    List<UserSubscription> findByUserId(String userId);
    List<UserSubscription> findByUserIdAndStatus(String userId, String status);
    Optional<UserSubscription> findFirstByUserIdAndStatusOrderByCreatedAtDesc(String userId, String status);
    Optional<UserSubscription> findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
            String userId, String status, LocalDateTime now);
    List<UserSubscription> findByStatusAndEndDateBeforeOrderByEndDateAsc(
            String status, LocalDateTime now, Pageable pageable);
    List<UserSubscription> findByStatusAndStartDateLessThanEqualOrderByStartDateAsc(
            String status, LocalDateTime now, Pageable pageable);
    Optional<UserSubscription> findByAdminSubscriptionId(Long adminSubscriptionId);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("""
            select subscription from UserSubscription subscription
            where subscription.userId = :userId and subscription.status = :status
            order by subscription.createdAt desc
            """)
    List<UserSubscription> findByUserIdAndStatusForUpdate(
            @Param("userId") String userId,
            @Param("status") String status);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("""
            select subscription from UserSubscription subscription
            where subscription.userId = :userId and subscription.status = :status
            order by subscription.startDate asc, subscription.id asc
            """)
    List<UserSubscription> findByUserIdAndStatusOrderByStartDateForUpdate(
            @Param("userId") String userId,
            @Param("status") String status);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select subscription from UserSubscription subscription where subscription.id = :id")
    Optional<UserSubscription> findByIdForUpdate(@Param("id") Long id);

    @Query("select distinct subscription.userId from UserSubscription subscription where subscription.tier.id = :tierId and subscription.status = 'ACTIVE'")
    List<String> findDistinctActiveUserIdsByTierId(@Param("tierId") Long tierId);
}
