package com.loccoc.payment.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import com.loccoc.payment.repository.TierRepository;
import com.loccoc.payment.repository.UserSubscriptionRepository;
import java.math.BigDecimal;
import java.time.Duration;
import java.time.LocalDateTime;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

@Service
@RequiredArgsConstructor
@Slf4j
public class SubscriptionService {
    private static final List<String> PAID_CODES = List.of("GOLD", "PRO", "VIP");
    public record Plan(Long id, String code, String name, String description, long price, int durationDays) {}

    private final UserSubscriptionRepository subscriptions;
    private final TierRepository tiers;
    private final PaymentTransactionRepository payments;
    private final BillingAccountLock accountLock;
    private final StringRedisTemplate redis;
    private final KafkaTemplate<String, String> kafka;
    private final ObjectMapper json;

    public List<Plan> availablePlans() {
        var offers = tiers.findByIsActiveTrueAndCodeIn(PAID_CODES).stream().filter(SubscriptionService::isPurchasable).toList();
        boolean goldExists = offers.stream().anyMatch(tier -> "GOLD".equals(tier.getCode()));
        return offers.stream()
                .filter(tier -> !goldExists || !"PRO".equals(tier.getCode()))
                .sorted(Comparator.comparing(SubscriptionService::displayCode))
                .map(tier -> new Plan(tier.getId(), displayCode(tier), "Gói " + displayCode(tier),
                        tier.getDescription(), tier.getPrice().longValueExact(), tier.getDurationDays()))
                .toList();
    }

    static boolean isPurchasable(Tier tier) {
        return Boolean.TRUE.equals(tier.getIsActive()) && PAID_CODES.contains(tier.getCode())
                && tier.getDurationDays() != null && tier.getDurationDays() > 0
                && tier.getPrice() != null && tier.getPrice().signum() > 0 && tier.getPrice().stripTrailingZeros().scale() <= 0;
    }

    static String displayCode(Tier tier) {
        return "PRO".equals(tier.getCode()) ? "GOLD" : tier.getCode();
    }

    public List<UserSubscription> getUserSubscriptions(String userId) {
        return subscriptions.findByUserId(userId);
    }

    public Optional<UserSubscription> getActiveSubscription(String userId) {
        return subscriptions.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                userId, "ACTIVE", LocalDateTime.now());
    }

    @Transactional(isolation = Isolation.READ_COMMITTED)
    public void processSuccessfulPayment(Long orderCode, Long amount, String linkId, String reference) {
        if (orderCode == null || amount == null || linkId == null || !linkId.matches("[A-Za-z0-9-]{8,100}")) return;
        var owner = payments.findOwner(orderCode);
        if (owner.isEmpty()) return; // PayOS sends a signed test order when confirming the webhook.

        accountLock.acquire(owner.get());
        var order = payments.lockOrder(orderCode).orElseThrow();
        if ("SUCCESS".equals(order.getStatus())) return;
        if (!"PAYOS".equals(order.getProvider())
                || order.getAmount().compareTo(BigDecimal.valueOf(amount)) != 0
                || (order.getPaymentLinkId() != null && !order.getPaymentLinkId().equals(linkId))) {
            log.warn("Ignoring PayOS confirmation inconsistent with order {}", orderCode);
            return;
        }

        Tier tier = tiers.findById(order.getTierId()).orElseThrow();
        int days = order.getDurationDays() != null ? order.getDurationDays() : tier.getDurationDays();
        LocalDateTime now = LocalDateTime.now();
        var subscription = getActiveSubscription(order.getUserId()).orElseGet(() -> UserSubscription.builder()
                .userId(order.getUserId()).status("ACTIVE").startDate(now).endDate(now).build());
        // A delayed Gold payment must not remove a VIP entitlement already active.
        if (subscription.getTier() == null || !"VIP".equals(subscription.getTier().getCode())) {
            subscription.setTier(tier);
        }
        subscription.setEndDate(subscription.getEndDate().plusDays(days));
        subscriptions.save(subscription);

        order.setStatus("SUCCESS");
        order.setPaymentLinkId(linkId);
        if (reference != null && reference.length() <= 100) order.setPaymentReference(reference);

        String userId = order.getUserId();
        String code = subscription.getTier().getCode();
        LocalDateTime end = subscription.getEndDate();
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                publishUpgrade(userId, code, orderCode, end);
            }
        });
    }

    private void publishUpgrade(String userId, String tier, Long orderCode, LocalDateTime end) {
        try {
            Duration remaining = Duration.between(LocalDateTime.now(), end);
            if (!remaining.isZero() && !remaining.isNegative()) {
                redis.opsForValue().set("user:" + userId + ":tier", tier, remaining);
            }
        } catch (Exception error) {
            log.warn("Could not cache subscription for order {}", orderCode);
        }
        try {
            Object eventUserId = userId.matches("\\d+") ? Long.valueOf(userId) : userId;
            String event = json.writeValueAsString(Map.of("eventType", "SUBSCRIPTION_TIER_UPGRADED",
                    "userId", eventUserId, "tierCode", tier, "orderCode", orderCode, "endDate", end.toString()));
            kafka.send("subscription.events", "user-" + userId, event).whenComplete((result, error) -> {
                if (error != null) log.warn("Could not publish subscription for order {}", orderCode);
            });
        } catch (Exception error) {
            log.warn("Could not publish subscription for order {}", orderCode);
        }
    }
}
