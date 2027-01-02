package com.loccoc.admin.repository;

import com.loccoc.admin.model.entity.Tier;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;
import java.time.LocalDateTime;

@Repository
public interface TierRepository extends JpaRepository<Tier, Long> {
    Optional<Tier> findByCode(String code);
    boolean existsByCodeIgnoreCase(String code);
    List<Tier> findByIsActive(Boolean isActive);
    long countByIsActiveTrue();

    @Query("""
            SELECT t.code, t.name, t.price, COUNT(s), t.durationDays, t.isActive
            FROM Tier t
            LEFT JOIN UserSubscription s
                ON s.tier.id = t.id AND s.status = 'ACTIVE' AND s.endDate > :now
            GROUP BY t.id, t.code, t.name, t.price, t.durationDays, t.isActive
            ORDER BY t.id
            """)
    List<Object[]> countCurrentActiveSubscriptionsByTier(@Param("now") LocalDateTime now);
}
