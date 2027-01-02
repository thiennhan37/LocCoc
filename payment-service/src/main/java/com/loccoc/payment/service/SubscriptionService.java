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
import java.util.Comparator;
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
    private static final List<String> PAID_CODES = List.of("GOLD", "PRO", "VIP");
    public record Plan(Long id, String code, String name, String description, long price, int durationDays) {}

    private static final Map<String, Integer> TIER_PRIORITIES = Map.of(
            "FREE", 0,
            "PRO", 1,
            "VIP", 2,
            "ENTERPRISE", 3
    );

    private final UserSubscriptionRepository subscriptionRepository;
    private final TierRepository tierRepository;
    private final PaymentTransactionRepository paymentRepo;
    private final SubscriptionCycleRepository cycleRepository;
    private final SubscriptionUserLockRepository userLockRepository;
    private final PaymentOutboxEventRepository outboxRepository;
    private final StringRedisTemplate redisTemplate;
    private final ObjectMapper objectMapper;

    public List<Plan> availablePlans() {
        List<Tier> offers = tierRepository.findByIsActiveTrueAndCodeIn(PAID_CODES).stream()
                .filter(SubscriptionService::isPurchasable)
                .toList();
        boolean goldExists = offers.stream().anyMatch(tier -> "GOLD".equals(tier.getCode()));
        return offers.stream()
                .filter(tier -> !goldExists || !"PRO".equals(tier.getCode()))
                .sorted(Comparator.comparing(SubscriptionService::displayCode))
                .map(tier -> new Plan(
                        tier.getId(),
                        displayCode(tier),
                        "Gói " + displayCode(tier),
                        tier.getDescription(),
                        tier.getPrice().longValueExact(),
                        tier.getDurationDays()
                ))
                .toList();
    }

    static boolean isPurchasable(Tier tier) {
        return Boolean.TRUE.equals(tier.getIsActive())
                && PAID_CODES.contains(tier.getCode())
                && tier.getDurationDays() != null
                && tier.getDurationDays() > 0
                && tier.getPrice() != null
                && tier.getPrice().signum() > 0
                && tier.getPrice().stripTrailingZeros().scale() <= 0;
    }

    static String displayCode(Tier tier) {
        return "PRO".equals(tier.getCode()) ? "GOLD" : tier.getCode();
    }

    @Transactional
    public List<UserSubscription> getUserSubscriptions(String userId) {
        String canonicalUserId = requireUuid(userId);
        LocalDateTime now = nowUtc();
        userLockRepository.lockUser(canonicalUserId);
        SubscriptionProgress progress = advanceUserSubscriptionLocked(canonicalUserId, now);
        PriorityProgress priority = prioritizeAfterAdvance(canonicalUserId, now, progress);
        queuePriorityEventIfNeeded(canonicalUserId, progress, priority);
        if (progress.changed() || priority.changed()) {
            afterCommit(() -> refreshUserTierCache(canonicalUserId));
        }
        return subscriptionRepository.findByUserId(canonicalUserId);
    }

    @Transactional
    public Optional<UserSubscription> getActiveSubscription(String userId) {
        String canonicalUserId = requireUuid(userId);
        LocalDateTime now = nowUtc();
        userLockRepository.lockUser(canonicalUserId);
        SubscriptionProgress progress = advanceUserSubscriptionLocked(canonicalUserId, now);
        PriorityProgress priority = prioritizeAfterAdvance(canonicalUserId, now, progress);
        queuePriorityEventIfNeeded(canonicalUserId, progress, priority);
        if (progress.changed() || priority.changed()) {
            afterCommit(() -> refreshUserTierCache(canonicalUserId));
        }
        return subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                canonicalUserId,
                "ACTIVE",
                now
        );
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
        boolean lateVerifiedSuccess = Set.of("FAILED", "CANCELLED").contains(currentStatus)
                && "SUCCESS".equals(paymentStatus);
        if (!"PENDING".equals(currentStatus) && !lateVerifiedSuccess) {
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
        SubscriptionProgress progress = advanceUserSubscriptionLocked(tx.getUserId(), now);
        List<UserSubscription> activeSubscriptions =
                subscriptionRepository.findByUserIdAndStatusForUpdate(tx.getUserId(), "ACTIVE");
        UserSubscription current = activeSubscriptions.stream()
                .filter(subscription -> subscription.getEndDate() != null && subscription.getEndDate().isAfter(now))
                .findFirst()
                .orElse(null);
        List<UserSubscription> extraActiveSubscriptions = activeSubscriptions.stream()
                .filter(subscription -> !subscription.equals(current))
                .toList();
        extraActiveSubscriptions.forEach(subscription -> subscription.setStatus(
                subscription.getEndDate() != null && subscription.getEndDate().isAfter(now)
                        ? "REPLACED"
                        : "EXPIRED"
        ));
        if (!extraActiveSubscriptions.isEmpty()) {
            subscriptionRepository.saveAll(extraActiveSubscriptions);
        }

        LocalDateTime cycleStart;
        LocalDateTime cycleEnd;
        UserSubscription target;
        List<UserSubscription> scheduledSubscriptions = new ArrayList<>(
                subscriptionRepository.findByUserIdAndStatusOrderByStartDateForUpdate(
                        tx.getUserId(),
                        "SCHEDULED"
                )
        );
        if (current != null && current.getTier().getId().equals(tier.getId())) {
            cycleStart = current.getEndDate();
            cycleEnd = cycleStart.plusDays(tier.getDurationDays());
            current.setEndDate(cycleEnd);
            shiftScheduledSubscriptions(scheduledSubscriptions, Duration.ofDays(tier.getDurationDays()));
            if (!scheduledSubscriptions.isEmpty()) {
                subscriptionRepository.saveAll(scheduledSubscriptions);
            }
            target = current;
        } else {
            cycleStart = now;
            cycleEnd = cycleStart.plusDays(tier.getDurationDays());
            shiftScheduledSubscriptions(scheduledSubscriptions, Duration.ofDays(tier.getDurationDays()));
            if (current != null) {
                Duration remainingDuration = Duration.between(now, current.getEndDate());
                current.setStatus("SCHEDULED");
                current.setStartDate(cycleEnd);
                current.setEndDate(cycleEnd.plus(remainingDuration));
                scheduledSubscriptions.add(current);
            }
            if (!scheduledSubscriptions.isEmpty()) {
                subscriptionRepository.saveAll(scheduledSubscriptions);
            }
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

        List<UserSubscription> activeForPriority = new ArrayList<>(activeSubscriptions);
        if ("ACTIVE".equals(saved.getStatus()) && !activeForPriority.contains(saved)) {
            activeForPriority.add(saved);
        }
        List<UserSubscription> scheduledForPriority = new ArrayList<>(scheduledSubscriptions);
        if (current != null
                && "SCHEDULED".equals(current.getStatus())
                && !scheduledForPriority.contains(current)) {
            scheduledForPriority.add(current);
        }
        PriorityProgress priority = prioritizeSubscriptionsLocked(
                now,
                activeForPriority,
                scheduledForPriority
        );
        if ("ACTIVE".equals(saved.getStatus())) {
            queueSubscriptionEvent("TIER_UPGRADED", tx.getUserId(), subscriptionEventData(saved, orderCode));
        } else if (progress.activatedSubscription() != null || priority.activeChanged()) {
            queuePriorityEventIfNeeded(tx.getUserId(), progress, priority);
        }
        afterCommit(() -> refreshUserTierCache(tx.getUserId()));
    }

    @Transactional
    public int expireDueSubscriptions() {
        LocalDateTime now = nowUtc();
        List<UserSubscription> activeCandidates = subscriptionRepository
                .findByStatusAndEndDateBeforeOrderByEndDateAsc("ACTIVE", now, PageRequest.of(0, 100));
        List<UserSubscription> scheduledCandidates = subscriptionRepository
                .findByStatusAndStartDateLessThanEqualOrderByStartDateAsc(
                        "SCHEDULED",
                        now,
                        PageRequest.of(0, 100)
                );
        Set<String> candidateUserIds = new LinkedHashSet<>();
        activeCandidates.forEach(candidate -> candidateUserIds.add(requireUuid(candidate.getUserId())));
        scheduledCandidates.forEach(candidate -> candidateUserIds.add(requireUuid(candidate.getUserId())));
        Set<String> affectedUserIds = new LinkedHashSet<>();
        int expiredCount = 0;

        for (String userId : candidateUserIds) {
            userLockRepository.lockUser(userId);
            SubscriptionProgress progress = advanceUserSubscriptionLocked(userId, now);
            PriorityProgress priority = prioritizeAfterAdvance(userId, now, progress);
            queuePriorityEventIfNeeded(userId, progress, priority);
            if (progress.changed() || priority.changed()) affectedUserIds.add(userId);
            expiredCount += progress.expiredCount();
        }

        afterCommit(() -> affectedUserIds.forEach(this::refreshUserTierCache));
        return expiredCount;
    }

    private SubscriptionProgress advanceUserSubscriptionLocked(String userId, LocalDateTime now) {
        boolean changed = false;
        int expiredCount = 0;
        List<UserSubscription> activeSubscriptions =
                subscriptionRepository.findByUserIdAndStatusForUpdate(userId, "ACTIVE");

        for (UserSubscription subscription : activeSubscriptions) {
            if (subscription.getEndDate() != null && !subscription.getEndDate().isAfter(now)) {
                subscription.setStatus("EXPIRED");
                subscriptionRepository.save(subscription);
                queueSubscriptionEvent("SUBSCRIPTION_EXPIRED", userId, subscriptionEventData(subscription));
                changed = true;
                expiredCount++;
            }
        }

        boolean hasCurrentSubscription = activeSubscriptions.stream()
                .anyMatch(subscription -> "ACTIVE".equals(subscription.getStatus())
                        && subscription.getEndDate() != null
                        && subscription.getEndDate().isAfter(now));
        if (hasCurrentSubscription) {
            return new SubscriptionProgress(expiredCount, changed, null);
        }

        List<UserSubscription> scheduledSubscriptions = new ArrayList<>(
                subscriptionRepository.findByUserIdAndStatusOrderByStartDateForUpdate(userId, "SCHEDULED")
        );
        if (scheduledSubscriptions.isEmpty()
                || scheduledSubscriptions.stream().noneMatch(subscription ->
                        !subscription.getStartDate().isAfter(now))) {
            return new SubscriptionProgress(expiredCount, changed, null);
        }

        scheduledSubscriptions.sort(subscriptionPriorityComparator());
        UserSubscription nextSubscription = scheduledSubscriptions.get(0);
        LocalDateTime nextStart = now;

        for (int index = 0; index < scheduledSubscriptions.size(); index++) {
            UserSubscription scheduled = scheduledSubscriptions.get(index);
            Duration duration = subscriptionDuration(scheduled);
            scheduled.setStartDate(nextStart);
            scheduled.setEndDate(nextStart.plus(duration));
            if (index == 0) scheduled.setStatus("ACTIVE");
            nextStart = scheduled.getEndDate();
        }
        subscriptionRepository.saveAll(scheduledSubscriptions);
        return new SubscriptionProgress(expiredCount, true, nextSubscription);
    }

    private PriorityProgress prioritizeSubscriptionsLocked(String userId, LocalDateTime now) {
        return prioritizeSubscriptionsLocked(
                now,
                subscriptionRepository.findByUserIdAndStatusForUpdate(userId, "ACTIVE"),
                subscriptionRepository.findByUserIdAndStatusOrderByStartDateForUpdate(userId, "SCHEDULED")
        );
    }

    private PriorityProgress prioritizeAfterAdvance(
            String userId,
            LocalDateTime now,
            SubscriptionProgress progress
    ) {
        if (progress.activatedSubscription() != null) {
            return new PriorityProgress(false, false, progress.activatedSubscription());
        }
        return prioritizeSubscriptionsLocked(userId, now);
    }

    private PriorityProgress prioritizeSubscriptionsLocked(
            LocalDateTime now,
            List<UserSubscription> activeRows,
            List<UserSubscription> scheduledRows
    ) {
        List<UserSubscription> active = activeRows.stream()
                .filter(subscription -> "ACTIVE".equals(subscription.getStatus())
                        && subscription.getEndDate() != null
                        && subscription.getEndDate().isAfter(now))
                .toList();
        List<UserSubscription> scheduled = scheduledRows.stream()
                .filter(subscription -> "SCHEDULED".equals(subscription.getStatus()))
                .toList();
        List<UserSubscription> candidates = new ArrayList<>(active);
        candidates.addAll(scheduled);
        if (candidates.isEmpty()) {
            return new PriorityProgress(false, false, null);
        }

        Map<UserSubscription, Duration> durations = new LinkedHashMap<>();
        for (UserSubscription subscription : active) {
            durations.put(subscription, Duration.between(now, subscription.getEndDate()));
        }
        for (UserSubscription subscription : scheduled) {
            durations.put(subscription, subscriptionDuration(subscription));
        }

        candidates.sort(subscriptionPriorityComparator());
        UserSubscription previousActive = active.isEmpty() ? null : active.get(0);
        UserSubscription desiredActive = active.isEmpty() ? null : candidates.get(0);
        boolean keepCurrentActive = active.size() == 1 && desiredActive == previousActive;
        List<UserSubscription> changedSubscriptions = new ArrayList<>();

        if (keepCurrentActive) {
            LocalDateTime nextStart = previousActive.getEndDate();
            for (UserSubscription subscription : candidates) {
                if (subscription == previousActive) continue;
                Duration duration = durations.get(subscription);
                LocalDateTime nextEnd = nextStart.plus(duration);
                if (!"SCHEDULED".equals(subscription.getStatus())
                        || !nextStart.equals(subscription.getStartDate())
                        || !nextEnd.equals(subscription.getEndDate())) {
                    subscription.setStatus("SCHEDULED");
                    subscription.setStartDate(nextStart);
                    subscription.setEndDate(nextEnd);
                    changedSubscriptions.add(subscription);
                }
                nextStart = nextEnd;
            }
        } else if (!active.isEmpty()) {
            LocalDateTime nextStart = now;
            for (int index = 0; index < candidates.size(); index++) {
                UserSubscription subscription = candidates.get(index);
                Duration duration = durations.get(subscription);
                LocalDateTime nextEnd = nextStart.plus(duration);
                String desiredStatus = index == 0 ? "ACTIVE" : "SCHEDULED";
                if (!desiredStatus.equals(subscription.getStatus())
                        || !nextStart.equals(subscription.getStartDate())
                        || !nextEnd.equals(subscription.getEndDate())) {
                    subscription.setStatus(desiredStatus);
                    subscription.setStartDate(nextStart);
                    subscription.setEndDate(nextEnd);
                    changedSubscriptions.add(subscription);
                }
                nextStart = nextEnd;
            }
        } else {
            LocalDateTime nextStart = scheduled.stream()
                    .map(UserSubscription::getStartDate)
                    .min(Comparator.naturalOrder())
                    .orElse(now);
            for (UserSubscription subscription : candidates) {
                Duration duration = durations.get(subscription);
                LocalDateTime nextEnd = nextStart.plus(duration);
                if (!nextStart.equals(subscription.getStartDate())
                        || !nextEnd.equals(subscription.getEndDate())) {
                    subscription.setStartDate(nextStart);
                    subscription.setEndDate(nextEnd);
                    changedSubscriptions.add(subscription);
                }
                nextStart = nextEnd;
            }
        }

        if (!changedSubscriptions.isEmpty()) {
            subscriptionRepository.saveAll(changedSubscriptions);
        }
        boolean activeChanged = !active.isEmpty()
                && (active.size() != 1 || desiredActive != previousActive);
        return new PriorityProgress(!changedSubscriptions.isEmpty(), activeChanged, desiredActive);
    }

    private Comparator<UserSubscription> subscriptionPriorityComparator() {
        return Comparator.comparingInt(this::tierPriority)
                .reversed()
                .thenComparing(
                        UserSubscription::getCreatedAt,
                        Comparator.nullsLast(Comparator.naturalOrder())
                )
                .thenComparing(
                        UserSubscription::getId,
                        Comparator.nullsLast(Comparator.naturalOrder())
                );
    }

    private int tierPriority(UserSubscription subscription) {
        String tierCode = subscription.getTier().getCode();
        if (tierCode == null) return -1;
        return TIER_PRIORITIES.getOrDefault(tierCode.toUpperCase(Locale.ROOT), -1);
    }

    private Duration subscriptionDuration(UserSubscription subscription) {
        if (subscription.getStartDate() == null
                || subscription.getEndDate() == null
                || !subscription.getEndDate().isAfter(subscription.getStartDate())) {
            throw new IllegalStateException(
                    "Subscription " + subscription.getId() + " has an invalid entitlement period"
            );
        }
        return Duration.between(subscription.getStartDate(), subscription.getEndDate());
    }

    private void queuePriorityEventIfNeeded(
            String userId,
            SubscriptionProgress progress,
            PriorityProgress priority
    ) {
        if (priority.activeSubscription() != null
                && (progress.activatedSubscription() != null || priority.activeChanged())) {
            queueSubscriptionEvent(
                    "TIER_UPGRADED",
                    userId,
                    subscriptionEventData(priority.activeSubscription())
            );
        }
    }

    private void shiftScheduledSubscriptions(List<UserSubscription> scheduledSubscriptions, Duration duration) {
        for (UserSubscription scheduled : scheduledSubscriptions) {
            scheduled.setStartDate(scheduled.getStartDate().plus(duration));
            scheduled.setEndDate(scheduled.getEndDate().plus(duration));
        }
    }

    private Map<String, Object> subscriptionEventData(UserSubscription subscription) {
        return subscriptionEventData(subscription, null);
    }

    private Map<String, Object> subscriptionEventData(UserSubscription subscription, Long orderCode) {
        Map<String, Object> eventData = new LinkedHashMap<>();
        eventData.put("userId", subscription.getUserId());
        eventData.put("subscriptionId", subscription.getId());
        eventData.put("tierId", subscription.getTier().getId());
        eventData.put("tierCode", subscription.getTier().getCode());
        eventData.put("tierName", subscription.getTier().getName());
        eventData.put("status", subscription.getStatus());
        eventData.put("autoRenew", subscription.getAutoRenew());
        eventData.put("startDate", subscription.getStartDate().toString());
        eventData.put("endDate", subscription.getEndDate().toString());
        eventData.put("expiresAt", subscription.getEndDate().toInstant(ZoneOffset.UTC).toString());
        if (orderCode != null) eventData.put("orderCode", orderCode);
        return eventData;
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

    private record SubscriptionProgress(
            int expiredCount,
            boolean changed,
            UserSubscription activatedSubscription
    ) {
    }

    private record PriorityProgress(
            boolean changed,
            boolean activeChanged,
            UserSubscription activeSubscription
    ) {
    }
}
