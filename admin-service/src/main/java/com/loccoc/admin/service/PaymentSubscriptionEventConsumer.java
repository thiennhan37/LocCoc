package com.loccoc.admin.service;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.admin.model.entity.Tier;
import com.loccoc.admin.model.entity.UserSubscription;
import com.loccoc.admin.repository.TierRepository;
import com.loccoc.admin.repository.UserSubscriptionRepository;
import com.loccoc.admin.util.UuidUtils;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.kafka.annotation.KafkaListener;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;

@Service
@RequiredArgsConstructor
@Slf4j
public class PaymentSubscriptionEventConsumer {

    private final ObjectMapper objectMapper;
    private final TierRepository tierRepository;
    private final UserSubscriptionRepository subscriptionRepository;

    @KafkaListener(
            topics = "subscription.events",
            groupId = "admin-service-payment-subscription-sync-v1"
    )
    @Transactional
    public void consume(String payload) {
        JsonNode envelope;
        try {
            envelope = objectMapper.readTree(payload);
        } catch (JsonProcessingException ex) {
            throw new IllegalArgumentException("Invalid subscription event JSON", ex);
        }
        if (envelope == null || !envelope.isObject() || !envelope.path("eventType").isTextual()) {
            throw new IllegalArgumentException("Subscription event is incomplete");
        }

        String eventType = envelope.path("eventType").asText();
        if (!"TIER_UPGRADED".equals(eventType) && !"SUBSCRIPTION_EXPIRED".equals(eventType)) {
            return;
        }
        JsonNode data = envelope.path("data");
        if (!data.isObject()) {
            throw new IllegalArgumentException("Subscription event data is incomplete");
        }

        if ("TIER_UPGRADED".equals(eventType)) {
            synchronizeUpgrade(data);
        } else {
            synchronizeExpiration(data);
        }
    }

    private void synchronizeUpgrade(JsonNode data) {
        long paymentSubscriptionId = requiredPositiveLong(data, "subscriptionId");
        String userId = UuidUtils.requireUuid(requiredText(data, "userId"), "userId");
        String tierCode = requiredText(data, "tierCode");
        if (!"ACTIVE".equals(requiredText(data, "status"))) {
            throw new IllegalArgumentException("TIER_UPGRADED status must be ACTIVE");
        }
        if (!data.path("autoRenew").isBoolean()) {
            throw new IllegalArgumentException("TIER_UPGRADED autoRenew must be a boolean");
        }

        LocalDateTime startDate = requiredDate(data, "startDate");
        LocalDateTime endDate = requiredDate(data, "endDate");
        if (!endDate.isAfter(startDate)) {
            throw new IllegalArgumentException("Subscription endDate must be after startDate");
        }

        Tier tier = tierRepository.findByCode(tierCode)
                .orElseThrow(() -> new IllegalStateException("Tier not found: " + tierCode));
        UserSubscription target = subscriptionRepository.findByPaymentSubscriptionId(paymentSubscriptionId)
                .orElse(null);
        if (target != null && !userId.equals(target.getUserId())) {
            throw new IllegalStateException("Payment subscription belongs to a different user");
        }

        List<UserSubscription> replaced = new ArrayList<>();
        for (UserSubscription active : subscriptionRepository.findByUserIdAndStatus(userId, "ACTIVE")) {
            if (!Objects.equals(active.getPaymentSubscriptionId(), paymentSubscriptionId)) {
                active.setStatus("REPLACED");
                replaced.add(active);
            }
        }
        if (!replaced.isEmpty()) {
            subscriptionRepository.saveAll(replaced);
        }

        if (target == null) {
            target = new UserSubscription();
            target.setPaymentSubscriptionId(paymentSubscriptionId);
        }
        target.setUserId(userId);
        target.setTier(tier);
        target.setStatus("ACTIVE");
        target.setStartDate(startDate);
        target.setEndDate(endDate);
        target.setAutoRenew(data.path("autoRenew").asBoolean());
        target.setUpdatedByAdminId(null);
        subscriptionRepository.save(target);
        log.info("Synchronized payment subscription {} for user {}", paymentSubscriptionId, userId);
    }

    private void synchronizeExpiration(JsonNode data) {
        long paymentSubscriptionId = requiredPositiveLong(data, "subscriptionId");
        String userId = UuidUtils.requireUuid(requiredText(data, "userId"), "userId");
        if (!"EXPIRED".equals(requiredText(data, "status"))) {
            throw new IllegalArgumentException("SUBSCRIPTION_EXPIRED status must be EXPIRED");
        }

        subscriptionRepository.findByPaymentSubscriptionId(paymentSubscriptionId).ifPresent(subscription -> {
            if (!userId.equals(subscription.getUserId())) {
                throw new IllegalStateException("Payment subscription belongs to a different user");
            }
            if ("ACTIVE".equals(subscription.getStatus())) {
                subscription.setStatus("EXPIRED");
                subscriptionRepository.save(subscription);
                log.info("Marked payment subscription {} expired for user {}", paymentSubscriptionId, userId);
            }
        });
    }

    private String requiredText(JsonNode data, String field) {
        JsonNode value = data.path(field);
        if (!value.isTextual() || value.asText().isBlank()) {
            throw new IllegalArgumentException("Subscription event " + field + " is required");
        }
        return value.asText();
    }

    private long requiredPositiveLong(JsonNode data, String field) {
        JsonNode value = data.path(field);
        if (!value.isIntegralNumber() || !value.canConvertToLong() || value.asLong() <= 0) {
            throw new IllegalArgumentException("Subscription event " + field + " must be a positive integer");
        }
        return value.asLong();
    }

    private LocalDateTime requiredDate(JsonNode data, String field) {
        try {
            return LocalDateTime.parse(requiredText(data, field));
        } catch (RuntimeException ex) {
            throw new IllegalArgumentException("Subscription event " + field + " must be a local date-time", ex);
        }
    }
}
