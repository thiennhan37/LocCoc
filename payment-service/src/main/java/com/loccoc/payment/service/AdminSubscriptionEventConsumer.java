package com.loccoc.payment.service;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.repository.SubscriptionUserLockRepository;
import com.loccoc.payment.repository.TierRepository;
import com.loccoc.payment.repository.UserSubscriptionRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.kafka.annotation.KafkaListener;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Objects;
import java.util.UUID;

@Service
@RequiredArgsConstructor
@Slf4j
public class AdminSubscriptionEventConsumer {

    private final ObjectMapper objectMapper;
    private final TierRepository tierRepository;
    private final UserSubscriptionRepository subscriptionRepository;
    private final SubscriptionUserLockRepository userLockRepository;
    private final SubscriptionService subscriptionService;

    @KafkaListener(
            topics = "subscription.events",
            groupId = "${spring.kafka.consumer.admin-subscription-group-id:payment-service-admin-subscription-sync}"
    )
    @Transactional
    public void consume(String payload) {
        SubscriptionEvent event;
        try {
            event = objectMapper.readValue(payload, SubscriptionEvent.class);
        } catch (JsonProcessingException ex) {
            throw new IllegalArgumentException("Invalid subscription event JSON", ex);
        }
        if (event == null) {
            throw new IllegalArgumentException("Subscription event is incomplete");
        }
        if (!"TIER_OVERRIDDEN".equals(event.eventType())) {
            return;
        }
        if (event.data() == null) {
            throw new IllegalArgumentException("Subscription event is incomplete");
        }

        SubscriptionData data = event.data();
        validate(data);
        Tier tier = tierRepository.findById(data.tierId())
                .orElseThrow(() -> new IllegalStateException("Tier not found: " + data.tierId()));

        userLockRepository.lockUser(data.userId());
        if (data.replacedSubscriptionId() != null) {
            subscriptionRepository.findByAdminSubscriptionId(data.replacedSubscriptionId())
                    .ifPresent(previous -> {
                        previous.setStatus(data.replacedSubscriptionStatus());
                        subscriptionRepository.save(previous);
                    });
        }

        UserSubscription target = subscriptionRepository.findByAdminSubscriptionId(data.subscriptionId())
                .orElse(null);
        if (target == null) {
            target = new UserSubscription();
            target.setAdminSubscriptionId(data.subscriptionId());
        }
        List<UserSubscription> activeSubscriptions =
                subscriptionRepository.findByUserIdAndStatusForUpdate(data.userId(), "ACTIVE");
        UserSubscription finalTarget = target;
        List<UserSubscription> replaced = activeSubscriptions.stream()
                .filter(active -> !Objects.equals(active.getId(), finalTarget.getId())
                        && !Objects.equals(active.getAdminSubscriptionId(), data.subscriptionId()))
                .peek(active -> active.setStatus("REPLACED"))
                .toList();
        if (!replaced.isEmpty()) {
            subscriptionRepository.saveAll(replaced);
        }

        target.setUserId(data.userId());
        target.setTier(tier);
        target.setStatus(data.status());
        target.setStartDate(LocalDateTime.parse(data.startDate()));
        target.setEndDate(LocalDateTime.parse(data.endDate()));
        target.setAutoRenew(data.autoRenew());
        target.setUpdatedByAdminId(data.updatedByAdminId());
        subscriptionRepository.save(target);
        subscriptionService.refreshUserTierCacheAfterCommit(data.userId());
        log.info("Synchronized admin subscription {} for user {}", data.subscriptionId(), data.userId());
    }

    private void validate(SubscriptionData data) {
        if (data.subscriptionId() == null || data.subscriptionId() <= 0
                || data.userId() == null || data.tierId() == null || data.tierId() <= 0
                || data.status() == null || !"ACTIVE".equals(data.status())
                || data.startDate() == null || data.endDate() == null
                || data.autoRenew() == null || data.updatedByAdminId() == null) {
            throw new IllegalArgumentException("Admin subscription event data is invalid");
        }
        requireUuid(data.userId(), "userId");
        requireUuid(data.updatedByAdminId(), "updatedByAdminId");
        LocalDateTime startDate = LocalDateTime.parse(data.startDate());
        LocalDateTime endDate = LocalDateTime.parse(data.endDate());
        if (!endDate.isAfter(startDate)) {
            throw new IllegalArgumentException("Subscription endDate must be after startDate");
        }
        if (data.replacedSubscriptionId() != null
                && (data.replacedSubscriptionId() <= 0 || data.replacedSubscriptionStatus() == null
                || !List.of("REPLACED", "EXPIRED").contains(data.replacedSubscriptionStatus()))) {
            throw new IllegalArgumentException("Replaced subscription metadata is invalid");
        }
    }

    private void requireUuid(String value, String fieldName) {
        try {
            UUID.fromString(value);
        } catch (IllegalArgumentException ex) {
            throw new IllegalArgumentException(fieldName + " must be a UUID", ex);
        }
    }

    private record SubscriptionEvent(String eventType, SubscriptionData data) {
    }

    private record SubscriptionData(
            Long subscriptionId,
            String userId,
            Long tierId,
            String status,
            Boolean autoRenew,
            String startDate,
            String endDate,
            String updatedByAdminId,
            Long replacedSubscriptionId,
            String replacedSubscriptionStatus
    ) {
    }
}
