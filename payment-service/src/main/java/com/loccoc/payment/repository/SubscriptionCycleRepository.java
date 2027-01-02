package com.loccoc.payment.repository;

import com.loccoc.payment.model.entity.SubscriptionCycle;
import org.springframework.data.jpa.repository.JpaRepository;

public interface SubscriptionCycleRepository extends JpaRepository<SubscriptionCycle, Long> {
}
