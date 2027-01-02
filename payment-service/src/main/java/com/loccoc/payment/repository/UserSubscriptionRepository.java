package com.loccoc.payment.repository;

import com.loccoc.payment.model.entity.UserSubscription;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

@Repository
public interface UserSubscriptionRepository extends JpaRepository<UserSubscription, Long> {
    List<UserSubscription> findByUserId(String userId);
    Optional<UserSubscription> findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
            String userId, String status, LocalDateTime now);
}
