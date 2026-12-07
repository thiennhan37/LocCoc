package com.loccoc.payment.repository;

import com.loccoc.payment.model.entity.UserSubscription;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface UserSubscriptionRepository extends JpaRepository<UserSubscription, Long> {
    List<UserSubscription> findByUserId(String userId);
    List<UserSubscription> findByUserIdAndStatus(String userId, String status);
    Optional<UserSubscription> findFirstByUserIdAndStatusOrderByCreatedAtDesc(String userId, String status);
    Optional<UserSubscription> findByAdminSubscriptionId(Long adminSubscriptionId);
}
