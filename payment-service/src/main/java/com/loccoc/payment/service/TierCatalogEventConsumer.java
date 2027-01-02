package com.loccoc.payment.service;

import com.fasterxml.jackson.annotation.JsonAlias;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.repository.TierRepository;
import com.loccoc.payment.repository.UserSubscriptionRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.kafka.annotation.KafkaListener;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.util.HashSet;
import java.util.List;
import java.util.Optional;
import java.util.Set;

@Service
@RequiredArgsConstructor
@Slf4j
public class TierCatalogEventConsumer {

    private static final Set<String> SUPPORTED_EVENTS =
            Set.of("TIER_CREATED", "TIER_UPDATED", "TIER_DEACTIVATED");
    private static final String CATALOG_SNAPSHOT_EVENT = "TIER_CATALOG_SNAPSHOT";
    private static final String UPDATE_SQL = """
            UPDATE tiers
            SET code = ?, name = ?, description = ?, price = ?, duration_days = ?,
                limits_json = ?, features_json = ?, is_active = ?, updated_at = CURRENT_TIMESTAMP
            WHERE id = ?
            """;
    private static final String INSERT_SQL = """
            INSERT INTO tiers
                (id, code, name, description, price, duration_days, limits_json, features_json, is_active)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """;
    private static final String DEACTIVATE_STALE_TIER_SQL = """
            UPDATE tiers
            SET is_active = FALSE, updated_at = CURRENT_TIMESTAMP
            WHERE id = ? AND is_active = TRUE
            """;

    private final ObjectMapper objectMapper;
    private final TierRepository tierRepository;
    private final UserSubscriptionRepository subscriptionRepository;
    private final SubscriptionService subscriptionService;
    private final JdbcTemplate jdbcTemplate;

    @KafkaListener(
            topics = "tier.events",
            groupId = "${spring.kafka.consumer.tier-sync-group-id:payment-service-tier-sync}"
    )
    @Transactional
    public void consume(String payload) {
        TierEventEnvelope envelope;
        try {
            envelope = objectMapper.readValue(payload, TierEventEnvelope.class);
        } catch (JsonProcessingException ex) {
            throw new IllegalArgumentException("Invalid tier event JSON", ex);
        }
        if (envelope == null || envelope.eventType() == null || envelope.data() == null) {
            throw new IllegalArgumentException("Unsupported or incomplete tier event");
        }

        if (CATALOG_SNAPSHOT_EVENT.equals(envelope.eventType())) {
            synchronizeCatalogSnapshot(envelope.data());
            return;
        }
        if (!SUPPORTED_EVENTS.contains(envelope.eventType())) {
            throw new IllegalArgumentException("Unsupported or incomplete tier event");
        }

        TierSnapshot snapshot;
        try {
            snapshot = objectMapper.treeToValue(envelope.data(), TierSnapshot.class);
        } catch (JsonProcessingException ex) {
            throw new IllegalArgumentException("Invalid tier event data", ex);
        }
        validateSnapshot(snapshot);
        validateJson(snapshot.limitsJson(), "limitsJson");
        validateJson(snapshot.featuresJson(), "featuresJson");
        synchronizeTier(snapshot);
    }

    private void synchronizeCatalogSnapshot(JsonNode data) {
        JsonNode tiersNode = data.path("tiers");
        if (!tiersNode.isArray()) {
            throw new IllegalArgumentException("Tier catalog snapshot must contain a tiers array");
        }
        List<TierSnapshot> snapshots;
        try {
            snapshots = objectMapper.convertValue(tiersNode, new TypeReference<>() { });
        } catch (IllegalArgumentException ex) {
            throw new IllegalArgumentException("Invalid tier catalog snapshot data", ex);
        }

        Set<Long> tierIds = new HashSet<>();
        Set<String> tierCodes = new HashSet<>();
        for (TierSnapshot snapshot : snapshots) {
            validateSnapshot(snapshot);
            validateJson(snapshot.limitsJson(), "limitsJson");
            validateJson(snapshot.featuresJson(), "featuresJson");
            if (!tierIds.add(snapshot.id()) || !tierCodes.add(snapshot.code())) {
                throw new IllegalArgumentException("Tier catalog snapshot contains duplicate IDs or codes");
            }
        }
        snapshots.forEach(this::synchronizeTier);

        for (Tier existing : tierRepository.findAll()) {
            if (!tierIds.contains(existing.getId()) && Boolean.TRUE.equals(existing.getIsActive())) {
                int updated = jdbcTemplate.update(DEACTIVATE_STALE_TIER_SQL, existing.getId());
                if (updated > 0) {
                    subscriptionRepository.findDistinctActiveUserIdsByTierId(existing.getId())
                            .forEach(subscriptionService::refreshUserTierCacheAfterCommit);
                    log.info("Deactivated payment-only tier {} absent from admin catalog", existing.getCode());
                }
            }
        }
        log.info("Reconciled payment tier catalog from admin-service ({} tiers)", snapshots.size());
    }

    private void synchronizeTier(TierSnapshot snapshot) {
        if (tierRepository.existsById(snapshot.id())) {
            List<String> affectedUserIds = subscriptionRepository.findDistinctActiveUserIdsByTierId(snapshot.id());
            jdbcTemplate.update(
                    UPDATE_SQL,
                    snapshot.code(),
                    snapshot.name(),
                    snapshot.description(),
                    snapshot.price(),
                    snapshot.durationDays(),
                    snapshot.limitsJson(),
                    snapshot.featuresJson(),
                    snapshot.isActive(),
                    snapshot.id()
            );
            affectedUserIds.forEach(subscriptionService::refreshUserTierCacheAfterCommit);
            log.info("Synchronized tier {} from admin-service", snapshot.code());
            return;
        }

        Optional<Tier> existingCode = tierRepository.findByCode(snapshot.code());
        if (existingCode.isPresent() && !snapshot.id().equals(existingCode.get().getId())) {
            throw new IllegalStateException("Tier code already belongs to a different tier ID: " + snapshot.code());
        }
        jdbcTemplate.update(
                INSERT_SQL,
                snapshot.id(),
                snapshot.code(),
                snapshot.name(),
                snapshot.description(),
                snapshot.price(),
                snapshot.durationDays(),
                snapshot.limitsJson(),
                snapshot.featuresJson(),
                snapshot.isActive()
        );
        List<String> affectedUserIds = subscriptionRepository.findDistinctActiveUserIdsByTierId(snapshot.id());
        affectedUserIds.forEach(subscriptionService::refreshUserTierCacheAfterCommit);
        log.info("Created synchronized tier {} from admin-service", snapshot.code());
    }

    private void validateSnapshot(TierSnapshot snapshot) {
        if (snapshot.id() == null || snapshot.id() <= 0
                || snapshot.code() == null || snapshot.code().isBlank()
                || snapshot.name() == null || snapshot.name().isBlank()
                || snapshot.price() == null || snapshot.price().signum() < 0
                || snapshot.durationDays() == null || snapshot.durationDays() < 1
                || snapshot.isActive() == null) {
            throw new IllegalArgumentException("Tier event data is incomplete or invalid");
        }
    }

    private void validateJson(String rawJson, String fieldName) {
        if (rawJson == null || rawJson.isBlank()) {
            return;
        }
        try {
            objectMapper.readTree(rawJson);
        } catch (JsonProcessingException ex) {
            throw new IllegalArgumentException(fieldName + " in tier event must be valid JSON", ex);
        }
    }

    private record TierEventEnvelope(String eventType, JsonNode data) {
    }

    private record TierSnapshot(
            @JsonAlias("tierId") Long id,
            String code,
            String name,
            String description,
            BigDecimal price,
            Integer durationDays,
            String limitsJson,
            String featuresJson,
            Boolean isActive
    ) {
    }
}
