package com.loccoc.admin.repository;

import com.loccoc.admin.model.entity.Tier;
import com.loccoc.admin.model.entity.UserSubscription;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase.Replace;
import org.springframework.dao.DataIntegrityViolationException;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@DataJpaTest(properties = {
        "spring.datasource.url=jdbc:h2:mem:analytics;MODE=MySQL;DB_CLOSE_DELAY=-1",
        "spring.datasource.driver-class-name=org.h2.Driver",
        "spring.datasource.username=sa",
        "spring.datasource.password=",
        "spring.jpa.hibernate.ddl-auto=create-drop"
})
@AutoConfigureTestDatabase(replace = Replace.NONE)
class AnalyticsAggregationRepositoryTest {

    @Autowired
    private TierRepository tierRepository;
    @Autowired
    private UserSubscriptionRepository subscriptionRepository;

    @Test
    void aggregatesCurrentDistributionAndMonthlyRevenueExcludingFreeInactiveAndExpiredPlans() {
        LocalDateTime now = LocalDateTime.now();
        Tier pro = saveTier("PRO", "Pro", "300.00", 30, true);
        Tier annual = saveTier("ANNUAL", "Annual", "3650.00", 365, true);
        Tier free = saveTier("FREE", "Free", "0.00", 3650, true);
        Tier inactive = saveTier("OLD", "Old", "1000.00", 30, false);
        Tier expired = saveTier("EXPIRED", "Expired", "1000.00", 30, true);

        saveSubscription(pro, "ACTIVE", now.plusDays(5));
        saveSubscription(pro, "ACTIVE", now.plusDays(6));
        saveSubscription(annual, "ACTIVE", now.plusDays(20));
        saveSubscription(free, "ACTIVE", now.plusDays(40));
        saveSubscription(inactive, "ACTIVE", now.plusDays(50));
        saveSubscription(expired, "ACTIVE", now.minusSeconds(1));

        List<Object[]> rows = tierRepository.countCurrentActiveSubscriptionsByTier(now);
        Map<String, Long> counts = rows.stream().collect(Collectors.toMap(
                row -> (String) row[0],
                row -> ((Number) row[3]).longValue()
        ));
        Map<String, Object[]> rowsByTierCode = rows.stream().collect(Collectors.toMap(
                row -> (String) row[0],
                row -> row
        ));
        BigDecimal revenue = subscriptionRepository.sumMonthlyRevenueFromCurrentPaidSubscriptions(now);
        long activePaidSubscriptions = subscriptionRepository.countCurrentActivePaidSubscriptions(now);

        assertThat(counts).containsEntry("PRO", 2L)
                .containsEntry("ANNUAL", 1L)
                .containsEntry("FREE", 1L)
                .containsEntry("OLD", 1L)
                .containsEntry("EXPIRED", 0L);
        assertThat(rowsByTierCode.get("PRO")[4]).isEqualTo(30);
        assertThat(rowsByTierCode.get("ANNUAL")[4]).isEqualTo(365);
        assertThat(rowsByTierCode.get("OLD")[5]).isEqualTo(false);
        assertThat(revenue).isEqualByComparingTo("900.00");
        assertThat(activePaidSubscriptions).isEqualTo(4L);
    }

    @Test
    void keepsPaymentSubscriptionReferenceUniqueForIdempotentEventUpserts() {
        Tier vip = saveTier("VIP", "VIP", "89000.00", 30, true);
        UserSubscription first = subscription(vip, 902L);
        subscriptionRepository.saveAndFlush(first);

        UserSubscription duplicate = subscription(vip, 902L);
        assertThatThrownBy(() -> subscriptionRepository.saveAndFlush(duplicate))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    private Tier saveTier(String code, String name, String price, int durationDays, boolean active) {
        return tierRepository.saveAndFlush(Tier.builder()
                .code(code)
                .name(name)
                .price(new BigDecimal(price))
                .durationDays(durationDays)
                .isActive(active)
                .build());
    }

    private void saveSubscription(Tier tier, String status, LocalDateTime endDate) {
        subscriptionRepository.saveAndFlush(UserSubscription.builder()
                .userId("11111111-1111-4111-8111-111111111111")
                .tier(tier)
                .status(status)
                .startDate(LocalDateTime.now().minusDays(1))
                .endDate(endDate)
                .autoRenew(false)
                .build());
    }

    private UserSubscription subscription(Tier tier, Long paymentSubscriptionId) {
        return UserSubscription.builder()
                .userId("11111111-1111-4111-8111-111111111111")
                .paymentSubscriptionId(paymentSubscriptionId)
                .tier(tier)
                .status("ACTIVE")
                .startDate(LocalDateTime.now().minusDays(1))
                .endDate(LocalDateTime.now().plusDays(29))
                .autoRenew(false)
                .build();
    }
}
