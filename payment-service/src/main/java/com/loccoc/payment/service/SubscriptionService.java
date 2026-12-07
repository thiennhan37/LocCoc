package com.loccoc.payment.service;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import com.loccoc.payment.repository.TierRepository;
import com.loccoc.payment.repository.UserSubscriptionRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.Duration;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.Locale;
import java.util.UUID;

@Service
@RequiredArgsConstructor
@Slf4j
public class SubscriptionService {

    private final UserSubscriptionRepository subscriptionRepository;
    private final TierRepository tierRepository;
    private final PaymentTransactionRepository paymentRepo;
    private final StringRedisTemplate redisTemplate;
    private final KafkaTemplate<String, String> kafkaTemplate;
    private final ObjectMapper objectMapper;

    public List<UserSubscription> getUserSubscriptions(String userId) {
        return subscriptionRepository.findByUserId(requireUuid(userId));
    }

    public Optional<UserSubscription> getActiveSubscription(String userId) {
        userId = requireUuid(userId);
        Optional<UserSubscription> subOpt = subscriptionRepository.findFirstByUserIdAndStatusOrderByCreatedAtDesc(userId, "ACTIVE");
        if (subOpt.isPresent()) {
            UserSubscription sub = subOpt.get();
            if (sub.getEndDate() != null && sub.getEndDate().isBefore(LocalDateTime.now())) {
                log.info("Subscription id: {} for user: {} has expired. Marking as EXPIRED.", sub.getId(), userId);
                sub.setStatus("EXPIRED");
                subscriptionRepository.save(sub);
                try {
                    redisTemplate.delete("user:" + userId + ":tier");
                } catch (Exception e) {
                    log.warn("Failed to clear Redis cache for user {}: {}", userId, e.getMessage());
                }
                return Optional.empty();
            }
        }
        return subOpt;
    }

    @Transactional
    public void processPaymentWebhook(Long orderCode, Long verifiedAmount, String reference, String paymentStatus) {
        if (paymentStatus == null || !Set.of("SUCCESS", "FAILED", "CANCELLED").contains(paymentStatus)) {
            throw new IllegalArgumentException("Unsupported payment status");
        }
        PaymentTransaction tx = paymentRepo.findByOrderCodeForUpdate(orderCode)
                .orElseThrow(() -> new IllegalArgumentException("Payment order not found"));
        tx.setUserId(requireUuid(tx.getUserId()));

        if (verifiedAmount == null
                || tx.getAmount() == null
                || tx.getAmount().compareTo(BigDecimal.valueOf(verifiedAmount)) != 0) {
            log.warn("Rejecting PayOS webhook with amount mismatch for orderCode {}", orderCode);
            throw new IllegalArgumentException("Payment amount does not match the recorded order");
        }

        String currentStatus = tx.getStatus() == null ? "" : tx.getStatus().toUpperCase(Locale.ROOT);
        if (!"PENDING".equals(currentStatus)) {
            log.info("Order {} is already terminal with status {}; ignoring webhook replay or conflict", orderCode, currentStatus);
            return;
        }

        tx.setStatus(paymentStatus);
        tx.setPaymentReference(reference);
        paymentRepo.save(tx);

        if (!"SUCCESS".equals(paymentStatus)) {
            return;
        }

        Tier tier = tierRepository.findById(tx.getTierId())
                .orElseThrow(() -> new IllegalArgumentException("Tier not found: " + tx.getTierId()));

        LocalDateTime now = LocalDateTime.now();
        LocalDateTime endDate = now.plusDays(tier.getDurationDays());

        UserSubscription subscription = subscriptionRepository
                .findFirstByUserIdAndStatusOrderByCreatedAtDesc(tx.getUserId(), "ACTIVE")
                .map(sub -> {
                    sub.setTier(tier);
                    sub.setEndDate(sub.getEndDate().isAfter(now) ? sub.getEndDate().plusDays(tier.getDurationDays()) : endDate);
                    return sub;
                })
                .orElseGet(() -> UserSubscription.builder()
                        .userId(tx.getUserId())
                        .tier(tier)
                        .status("ACTIVE")
                        .startDate(now)
                        .endDate(endDate)
                        .autoRenew(false)
                        .build());

        UserSubscription saved = subscriptionRepository.save(subscription);

        // Update Redis cache
        updateRedisTierCache(tx.getUserId(), tier.getCode(), saved.getEndDate());

        // Publish a standard JSON event envelope for downstream projections.
        try {
            Map<String, Object> data = new LinkedHashMap<>();
            data.put("userId", tx.getUserId());
            data.put("subscriptionId", saved.getId());
            data.put("tierId", tier.getId());
            data.put("tierCode", tier.getCode());
            data.put("tierName", tier.getName());
            data.put("status", saved.getStatus());
            data.put("autoRenew", saved.getAutoRenew());
            data.put("startDate", saved.getStartDate().toString());
            data.put("endDate", saved.getEndDate().toString());
            data.put("expiresAt", saved.getEndDate().toInstant(ZoneOffset.UTC).toString());
            data.put("orderCode", orderCode);
            Map<String, Object> envelope = new LinkedHashMap<>();
            envelope.put("eventId", UUID.randomUUID().toString());
            envelope.put("eventType", "TIER_UPGRADED");
            envelope.put("timestamp", Instant.now().toString());
            envelope.put("version", "1.0");
            envelope.put("data", data);
            String eventPayload = objectMapper.writeValueAsString(envelope);
            kafkaTemplate.send("subscription.events", "user-" + tx.getUserId(), eventPayload);
            log.info("Published subscription.events for user: {}", tx.getUserId());
        } catch (JsonProcessingException e) {
            log.error("Failed to serialize subscription event for user {}", tx.getUserId(), e);
        } catch (Exception e) {
            log.warn("Failed to publish Kafka event for user {}: {}", tx.getUserId(), e.getMessage());
        }
    }

    private String requireUuid(String userId) {
        try {
            return UUID.fromString(userId).toString();
        } catch (IllegalArgumentException | NullPointerException ex) {
            throw new IllegalArgumentException("x-user-id must be a UUID", ex);
        }
    }

    private void updateRedisTierCache(String userId, String tierCode, LocalDateTime endDate) {
        try {
            long expiresAtMillis = endDate.toInstant(ZoneOffset.UTC).toEpochMilli();
            String cacheJson = objectMapper.writeValueAsString(Map.of(
                    "tierCode", tierCode,
                    "expiresAt", expiresAtMillis
            ));
            redisTemplate.opsForValue().set(
                    "user:" + userId + ":tier",
                    cacheJson,
                    Duration.ofSeconds(3600)
            );
        } catch (JsonProcessingException e) {
            log.error("Failed to serialize tier cache for user {}", userId, e);
        } catch (Exception e) {
            log.warn("Failed to update Redis cache for user {}: {}", userId, e.getMessage());
        }
    }
}
