package com.loccoc.admin.service;

import com.loccoc.admin.exception.ConflictException;
import com.loccoc.admin.exception.ResourceNotFoundException;
import com.loccoc.admin.model.dto.CreateTierRequest;
import com.loccoc.admin.model.dto.TierResponse;
import com.loccoc.admin.model.dto.UpdateTierRequest;
import com.loccoc.admin.model.entity.Tier;
import com.loccoc.admin.repository.TierRepository;
import com.loccoc.admin.security.AdminPrincipal;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;

@Service
@RequiredArgsConstructor
@Slf4j
public class TierAdminService {

    private static final String TIER_EVENTS_TOPIC = "tier.events";
    private static final String TIER_CATALOG_CACHE_KEY = "tiers:catalog";

    private final TierRepository tierRepository;
    private final AuditLogService auditLogService;
    private final AdminEventPublisher eventPublisher;
    private final StringRedisTemplate redisTemplate;

    public List<TierResponse> getAllTiers(Boolean activeOnly) {
        List<Tier> tiers = activeOnly == null
                ? tierRepository.findAll()
                : tierRepository.findByIsActive(activeOnly);
        return tiers.stream().map(TierResponse::fromEntity).toList();
    }

    @EventListener(ApplicationReadyEvent.class)
    public void publishCatalogSnapshot() {
        List<Tier> tiers = tierRepository.findAll();
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("tiers", tiers.stream().map(this::tierSnapshot).toList());
        eventPublisher.publish(TIER_EVENTS_TOPIC, "tier-catalog", "TIER_CATALOG_SNAPSHOT", data);
        log.info("Queued a catalog snapshot with {} tiers for payment-service synchronization", tiers.size());
    }

    public TierResponse getTierById(Long id) {
        return TierResponse.fromEntity(findTierOrThrow(id));
    }

    @Transactional
    public TierResponse createTier(AdminPrincipal principal, CreateTierRequest request) {
        String normalizedCode = request.getCode().trim().toUpperCase(Locale.ROOT);
        if (tierRepository.existsByCodeIgnoreCase(normalizedCode)) {
            throw new ConflictException("Tier with code already exists: " + normalizedCode);
        }

        eventPublisher.validateJsonStringIfPresent(request.getLimitsJson(), "limitsJson");
        eventPublisher.validateJsonStringIfPresent(request.getFeaturesJson(), "featuresJson");

        Tier tier = Tier.builder()
                .code(normalizedCode)
                .name(request.getName().trim())
                .description(request.getDescription())
                .price(request.getPrice())
                .durationDays(request.getDurationDays())
                .limitsJson(normalizeOptionalJson(request.getLimitsJson()))
                .featuresJson(normalizeOptionalJson(request.getFeaturesJson()))
                .isActive(true)
                .build();

        Tier saved = tierRepository.save(tier);

        Map<String, Object> auditDetails = new LinkedHashMap<>();
        auditDetails.put("tierId", saved.getId());
        auditDetails.put("tierCode", saved.getCode());
        auditDetails.put("price", saved.getPrice());
        auditDetails.put("durationDays", saved.getDurationDays());
        auditLogService.logAction(principal.adminId(), "CREATE_TIER", null, auditDetails, principal.clientIp());

        evictTierCatalogCache();
        publishTierEvent("TIER_CREATED", saved);
        return TierResponse.fromEntity(saved);
    }

    @Transactional
    public TierResponse updateTier(AdminPrincipal principal, Long id, UpdateTierRequest request) {
        Tier tier = findTierOrThrow(id);

        eventPublisher.validateJsonStringIfPresent(request.getLimitsJson(), "limitsJson");
        eventPublisher.validateJsonStringIfPresent(request.getFeaturesJson(), "featuresJson");

        Map<String, Object> changes = new LinkedHashMap<>();
        if (request.getName() != null) {
            String trimmedName = request.getName().trim();
            if (!Objects.equals(tier.getName(), trimmedName)) {
                tier.setName(trimmedName);
                changes.put("name", trimmedName);
            }
        }
        if (request.getDescription() != null && !Objects.equals(tier.getDescription(), request.getDescription())) {
            tier.setDescription(request.getDescription());
            changes.put("description", request.getDescription());
        }
        if (request.getPrice() != null && !Objects.equals(tier.getPrice(), request.getPrice())) {
            tier.setPrice(request.getPrice());
            changes.put("price", request.getPrice());
        }
        if (request.getDurationDays() != null && !Objects.equals(tier.getDurationDays(), request.getDurationDays())) {
            tier.setDurationDays(request.getDurationDays());
            changes.put("durationDays", request.getDurationDays());
        }
        if (request.getLimitsJson() != null) {
            String normalizedLimits = normalizeOptionalJson(request.getLimitsJson());
            if (!Objects.equals(tier.getLimitsJson(), normalizedLimits)) {
                tier.setLimitsJson(normalizedLimits);
                changes.put("limitsJson", normalizedLimits);
            }
        }
        if (request.getFeaturesJson() != null) {
            String normalizedFeatures = normalizeOptionalJson(request.getFeaturesJson());
            if (!Objects.equals(tier.getFeaturesJson(), normalizedFeatures)) {
                tier.setFeaturesJson(normalizedFeatures);
                changes.put("featuresJson", normalizedFeatures);
            }
        }
        boolean wasActive = Boolean.TRUE.equals(tier.getIsActive());
        if (request.getIsActive() != null && !Objects.equals(tier.getIsActive(), request.getIsActive())) {
            tier.setIsActive(request.getIsActive());
            changes.put("isActive", request.getIsActive());
        }

        if (changes.isEmpty()) {
            return TierResponse.fromEntity(tier);
        }

        Tier updated = tierRepository.save(tier);

        Map<String, Object> auditDetails = new LinkedHashMap<>();
        auditDetails.put("tierId", updated.getId());
        auditDetails.put("tierCode", updated.getCode());
        auditDetails.put("changes", changes);
        boolean deactivated = wasActive && Boolean.FALSE.equals(updated.getIsActive());
        String action = deactivated ? "DEACTIVATE_TIER" : "UPDATE_TIER";
        auditLogService.logAction(principal.adminId(), action, null, auditDetails, principal.clientIp());

        evictTierCatalogCache();
        publishTierEvent(deactivated ? "TIER_DEACTIVATED" : "TIER_UPDATED", updated);
        return TierResponse.fromEntity(updated);
    }

    @Transactional
    public TierResponse deactivateTier(AdminPrincipal principal, Long id) {
        Tier tier = findTierOrThrow(id);
        if (Boolean.FALSE.equals(tier.getIsActive())) {
            return TierResponse.fromEntity(tier);
        }
        tier.setIsActive(false);
        Tier updated = tierRepository.save(tier);

        Map<String, Object> auditDetails = new LinkedHashMap<>();
        auditDetails.put("tierId", updated.getId());
        auditDetails.put("tierCode", updated.getCode());
        auditDetails.put("isActive", false);
        auditLogService.logAction(principal.adminId(), "DEACTIVATE_TIER", null, auditDetails, principal.clientIp());

        evictTierCatalogCache();
        publishTierEvent("TIER_DEACTIVATED", updated);
        return TierResponse.fromEntity(updated);
    }

    private Tier findTierOrThrow(Long id) {
        return tierRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Tier not found with ID: " + id));
    }

    private String normalizeOptionalJson(String raw) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        return raw.trim();
    }

    private void evictTierCatalogCache() {
        Runnable eviction = this::evictTierCatalogCacheNow;
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() { eviction.run(); }
            });
            return;
        }
        eviction.run();
    }

    private void evictTierCatalogCacheNow() {
        try {
            redisTemplate.delete(TIER_CATALOG_CACHE_KEY);
        } catch (Exception ex) {
            log.warn("Failed to evict Redis tier catalog cache");
        }
    }

    private void publishTierEvent(String eventType, Tier tier) {
        eventPublisher.publish(TIER_EVENTS_TOPIC, "tier-" + tier.getCode(), eventType, tierSnapshot(tier));
    }

    private Map<String, Object> tierSnapshot(Tier tier) {
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("id", tier.getId());
        data.put("code", tier.getCode());
        data.put("name", tier.getName());
        data.put("description", tier.getDescription());
        data.put("price", tier.getPrice());
        data.put("durationDays", tier.getDurationDays());
        data.put("limitsJson", tier.getLimitsJson());
        data.put("featuresJson", tier.getFeaturesJson());
        data.put("isActive", tier.getIsActive());
        return data;
    }
}
