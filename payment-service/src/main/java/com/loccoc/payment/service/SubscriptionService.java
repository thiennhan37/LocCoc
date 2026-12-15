package com.loccoc.payment.service;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.PaymentOutboxEvent;
import com.loccoc.payment.model.entity.SubscriptionCycle;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import com.loccoc.payment.repository.PaymentOutboxEventRepository;
import com.loccoc.payment.repository.SubscriptionCycleRepository;
import com.loccoc.payment.repository.SubscriptionUserLockRepository;
import com.loccoc.payment.repository.TierRepository;
import com.loccoc.payment.repository.UserSubscriptionRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.dao.DataAccessException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.math.BigDecimal;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

@Service
@RequiredArgsConstructor
@Slf4j
public class SubscriptionService {

    private final UserSubscriptionRepository subscriptionRepository;
    private final TierRepository tierRepository;
    private final PaymentTransactionRepository paymentRepo;
    private final SubscriptionCycleRepository cycleRepository;
    private final SubscriptionUserLockRepository userLockRepository;
    private final PaymentOutboxEventRepository outboxRepository;
    private final StringRedisTemplate redisTemplate;
    private final ObjectMapper objectMapper;

    public List<UserSubscription> getUserSubscriptions(String userId) {
        return subscriptionRepository.findByUserId(requireUuid(userId));
    }

    public Optional<UserSubscription> getActiveSubscription(String userId) {
        userId = requireUuid(userId);
        Optional<UserSubscription> subOpt = subscriptionRepository.findFirstByUserIdAndStatusOrderByCreatedAtDesc(userId, "ACTIVE");
        if (subOpt.isPresent()) {
            UserSubscription sub = subOpt.get();
            if (sub.getEndDate() == null || !sub.getEndDate().isAfter(nowUtc())) {
                refreshUserTierCacheAfterCommit(userId);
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
        if (tier.getDurationDays() == null || tier.getDurationDays() <= 0) {
            throw new IllegalArgumentException("Tier duration must be positive");
        }

        userLockRepository.lockUser(tx.getUserId());
        LocalDateTime now = nowUtc();
        List<UserSubscription> activeSubscriptions =
                subscriptionRepository.findByUserIdAndStatusForUpdate(tx.getUserId(), "ACTIVE");
        UserSubscription current = activeSubscriptions.stream()
                .filter(subscription -> subscription.getEndDate() != null && subscription.getEndDate().isAfter(now))
                .findFirst()
                .orElse(null);

        activeSubscriptions.stream()
                .filter(subscription -> !subscription.equals(current))
                .forEach(subscription -> subscription.setStatus(
                        subscription.getEndDate() != null && subscription.getEndDate().isAfter(now)
                                ? "REPLACED"
                                : "EXPIRED"
                ));
        if (!activeSubscriptions.isEmpty()) {
            subscriptionRepository.saveAll(activeSubscriptions);
        }

        LocalDateTime cycleStart;
        LocalDateTime cycleEnd;
        UserSubscription target;
        if (current != null && current.getTier().getId().equals(tier.getId())) {
            cycleStart = current.getEndDate();
            cycleEnd = cycleStart.plusDays(tier.getDurationDays());
            current.setEndDate(cycleEnd);
            target = current;
        } else {
            if (current != null) {
                current.setStatus("REPLACED");
                subscriptionRepository.save(current);
            }
            cycleStart = now;
            cycleEnd = cycleStart.plusDays(tier.getDurationDays());
            target = UserSubscription.builder()
                    .userId(tx.getUserId())
                    .tier(tier)
                    .status("ACTIVE")
                    .startDate(cycleStart)
                    .endDate(cycleEnd)
                    .autoRenew(false)
                    .build();
        }

        UserSubscription saved = subscriptionRepository.save(target);
        cycleRepository.save(SubscriptionCycle.builder()
                .subscriptionId(saved.getId())
                .orderCode(orderCode)
                .tierId(tier.getId())
                .amount(tx.getAmount())
                .cycleStart(cycleStart)
                .cycleEnd(cycleEnd)
                .build());

        Map<String, Object> eventData = new LinkedHashMap<>();
        eventData.put("userId", tx.getUserId());
        eventData.put("subscriptionId", saved.getId());
        eventData.put("tierId", tier.getId());
        eventData.put("tierCode", tier.getCode());
        eventData.put("tierName", tier.getName());
        eventData.put("status", saved.getStatus());
        eventData.put("autoRenew", saved.getAutoRenew());
        eventData.put("startDate", saved.getStartDate().toString());
        eventData.put("endDate", saved.getEndDate().toString());
        eventData.put("expiresAt", saved.getEndDate().toInstant(ZoneOffset.UTC).toString());
        eventData.put("orderCode", orderCode);
        queueSubscriptionEvent("TIER_UPGRADED", tx.getUserId(), eventData);
        afterCommit(() -> refreshUserTierCache(tx.getUserId()));
    }

    @Transactional
    public int expireDueSubscriptions() {
        LocalDateTime now = nowUtc();
        List<UserSubscription> candidates = subscriptionRepository
                .findByStatusAndEndDateBeforeOrderByEndDateAsc("ACTIVE", now, PageRequest.of(0, 100));
        Set<String> affectedUserIds = new LinkedHashSet<>();
        List<Map<String, Object>> expirationEvents = new ArrayList<>();

        for (UserSubscription candidate : candidates) {
            String userId = requireUuid(candidate.getUserId());
            userLockRepository.lockUser(userId);
            UserSubscription subscription = subscriptionRepository.findByIdForUpdate(candidate.getId())
                    .orElse(null);
            if (subscription == null || !"ACTIVE".equals(subscription.getStatus())
                    || subscription.getEndDate() == null || !subscription.getEndDate().isBefore(now)) {
                continue;
            }

            subscription.setStatus("EXPIRED");
            subscriptionRepository.save(subscription);
            affectedUserIds.add(userId);

            Map<String, Object> eventData = new LinkedHashMap<>();
            eventData.put("userId", userId);
            eventData.put("subscriptionId", subscription.getId());
            eventData.put("tierId", subscription.getTier().getId());
            eventData.put("tierCode", subscription.getTier().getCode());
            eventData.put("status", "EXPIRED");
            eventData.put("expiresAt", subscription.getEndDate().toInstant(ZoneOffset.UTC).toString());
            expirationEvents.add(eventData);
        }

        expirationEvents.forEach(data -> queueSubscriptionEvent(
                "SUBSCRIPTION_EXPIRED", (String) data.get("userId"), data));
        afterCommit(() -> affectedUserIds.forEach(this::refreshUserTierCache));
        return expirationEvents.size();
    }

    public void refreshUserTierCacheAfterCommit(String userId) {
        String canonicalUserId = requireUuid(userId);
        afterCommit(() -> refreshUserTierCache(canonicalUserId));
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

    private void refreshUserTierCache(String userId) {
        Optional<UserSubscription> current;
        try {
            current = subscriptionRepository
                    .findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(userId, "ACTIVE", nowUtc());
        } catch (DataAccessException e) {
            log.error("Failed to load current subscription for Redis cache refresh for user {}", userId, e);
            return;
        }
        if (current.isPresent()) {
            UserSubscription subscription = current.get();
            updateRedisTierCache(userId, subscription.getTier().getCode(), subscription.getEndDate());
            return;
        }
        try {
            redisTemplate.delete("user:" + userId + ":tier");
        } catch (Exception e) {
            log.warn("Failed to clear Redis tier cache for user {}: {}", userId, e.getMessage());
        }
    }

    private void queueSubscriptionEvent(String eventType, String userId, Map<String, Object> data) {
        try {
            Map<String, Object> envelope = new LinkedHashMap<>();
            String eventId = UUID.randomUUID().toString();
            envelope.put("eventId", eventId);
            envelope.put("eventType", eventType);
            envelope.put("timestamp", Instant.now().toString());
            envelope.put("version", "1.0");
            envelope.put("data", data);
            String eventPayload = objectMapper.writeValueAsString(envelope);
            PaymentOutboxEvent outboxEvent = new PaymentOutboxEvent();
            outboxEvent.setEventId(eventId);
            outboxEvent.setTopic("subscription.events");
            outboxEvent.setEventKey("user-" + userId);
            outboxEvent.setPayload(eventPayload);
            outboxEvent.setCreatedAt(LocalDateTime.now(ZoneOffset.UTC));
            outboxEvent.setAttempts(0);
            outboxRepository.save(outboxEvent);
        } catch (JsonProcessingException e) {
            throw new IllegalStateException("Failed to serialize subscription event", e);
        }
    }

    private void afterCommit(Runnable action) {
        if (!TransactionSynchronizationManager.isSynchronizationActive()) {
            action.run();
            return;
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                action.run();
            }
        });
    }

    private LocalDateTime nowUtc() {
        return LocalDateTime.now(ZoneOffset.UTC);
    }
}
