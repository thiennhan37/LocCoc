package com.loccoc.admin.service;

import com.loccoc.admin.exception.ResourceNotFoundException;
import com.loccoc.admin.exception.UnauthorizedException;
import com.loccoc.admin.model.dto.OverrideTierRequest;
import com.loccoc.admin.model.dto.UserAdminQuery;
import com.loccoc.admin.model.dto.UserAdminResponse;
import com.loccoc.admin.model.dto.UserSubscriptionResponse;
import com.loccoc.admin.model.entity.Tier;
import com.loccoc.admin.model.entity.UserSubscription;
import com.loccoc.admin.repository.TierRepository;
import com.loccoc.admin.repository.UserSubscriptionRepository;
import com.loccoc.admin.security.AdminPrincipal;
import com.loccoc.admin.util.UuidUtils;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.time.Duration;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;

@Service
@RequiredArgsConstructor
@Slf4j
public class UserAdminService {

    private static final String SUBSCRIPTION_EVENTS_TOPIC = "subscription.events";
    private static final long TIER_CACHE_TTL_SECONDS = 3600;

    private final UserSubscriptionRepository subscriptionRepository;
    private final TierRepository tierRepository;
    private final AuditLogService auditLogService;
    private final StringRedisTemplate redisTemplate;
    private final AdminEventPublisher eventPublisher;
    private final UserDirectoryClient userDirectoryClient;

    public Page<UserAdminResponse> listUsers(UserAdminQuery query, String authorization) {
        if (authorization == null || !authorization.startsWith("Bearer ")) {
            throw new UnauthorizedException("Bearer authentication is required");
        }
        UserDirectoryClient.DirectoryPage directoryPage = userDirectoryClient.listUsers(query, authorization);
        List<UserAdminResponse> users = directoryPage.data().stream()
                .map(this::toAdminUserResponse)
                .toList();
        Pageable pageable = PageRequest.of(query.getPage(), query.getSize(), Sort.by("createdAt").descending());
        return new PageImpl<>(users, pageable, directoryPage.total());
    }

    private UserAdminResponse toAdminUserResponse(UserDirectoryClient.DirectoryUser user) {
        boolean tierIsCurrent = user.currentTierExpiresAt() != null
                && user.currentTierExpiresAt().isAfter(Instant.now());
        return UserAdminResponse.builder()
                .id(user.id())
                .email(user.email())
                .fullName(user.displayName())
                .username(user.username())
                .phoneNumber(user.phone())
                .role(user.role() != null ? user.role().toUpperCase(Locale.ROOT) : null)
                .status(toDisplayStatus(user.accountStatus()))
                .currentTierCode(tierIsCurrent ? user.currentTierCode() : null)
                .currentTierName(tierIsCurrent ? user.currentTierName() : null)
                .friendsCount(null)
                .momentsCount(null)
                .widgetsCount(null)
                .totalSpent(null)
                .createdAt(user.createdAt())
                .lastActiveAt(null)
                .avatarUrl(user.avatarUrl())
                .build();
    }

    private String toDisplayStatus(String accountStatus) {
        if (accountStatus == null) {
            return null;
        }
        return switch (accountStatus.toLowerCase(Locale.ROOT)) {
            case "active" -> "ACTIVE";
            case "suspended" -> "BANNED";
            case "pending_verification" -> "PENDING_VERIFICATION";
            case "deleted" -> "INACTIVE";
            default -> throw new IllegalStateException("Unsupported account status from User Service");
        };
    }

    public Page<UserSubscriptionResponse> getSubscriptions(String status, String tierCode, Pageable pageable) {
        String normalizedStatus = status != null && !status.isBlank() ? status.trim().toUpperCase(Locale.ROOT) : null;
        String normalizedTier = tierCode != null && !tierCode.isBlank() ? tierCode.trim().toUpperCase(Locale.ROOT) : null;

        Page<UserSubscription> page;
        if (normalizedStatus != null && normalizedTier != null) {
            page = subscriptionRepository.findByStatusAndTierCode(normalizedStatus, normalizedTier, pageable);
        } else if (normalizedStatus != null) {
            page = subscriptionRepository.findByStatus(normalizedStatus, pageable);
        } else if (normalizedTier != null) {
            page = subscriptionRepository.findByTierCode(normalizedTier, pageable);
        } else {
            page = subscriptionRepository.findAll(pageable);
        }
        return page.map(UserSubscriptionResponse::fromEntity);
    }

    public List<UserSubscriptionResponse> getUserSubscriptions(String userId) {
        String normalizedUserId = UuidUtils.requireUuid(userId, "userId");
        return subscriptionRepository.findByUserIdOrderByCreatedAtDesc(normalizedUserId).stream()
                .map(UserSubscriptionResponse::fromEntity)
                .toList();
    }

    @Transactional
    public UserSubscriptionResponse overrideUserTier(AdminPrincipal principal, String userId, OverrideTierRequest request) {
        String normalizedUserId = UuidUtils.requireUuid(userId, "userId");

        Tier tier = tierRepository.findById(request.getTierId())
                .orElseThrow(() -> new ResourceNotFoundException("Tier not found with ID: " + request.getTierId()));
        if (!Boolean.TRUE.equals(tier.getIsActive())) {
            throw new IllegalArgumentException("Cannot assign an inactive tier: " + tier.getCode());
        }

        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        Optional<UserSubscription> activeOpt = subscriptionRepository
                .findFirstByUserIdAndStatusOrderByCreatedAtDesc(normalizedUserId, "ACTIVE");

        UserSubscription targetSub;
        Long replacedSubscriptionId = null;
        String replacedSubscriptionStatus = null;
        if (activeOpt.isPresent()) {
            UserSubscription current = activeOpt.get();
            boolean stillValid = current.getEndDate() != null && current.getEndDate().isAfter(now);
            if (stillValid && current.getTier() != null && current.getTier().getId().equals(tier.getId())) {
                // Same active tier: extend endDate without losing remaining days.
                current.setEndDate(current.getEndDate().plusDays(request.getDurationDays()));
                current.setUpdatedByAdminId(principal.adminId());
                targetSub = current;
            } else {
                // Expired or switching to a different tier: close previous record cleanly.
                current.setStatus(stillValid ? "REPLACED" : "EXPIRED");
                current.setUpdatedByAdminId(principal.adminId());
                UserSubscription replaced = subscriptionRepository.save(current);
                replacedSubscriptionId = replaced.getId();
                replacedSubscriptionStatus = replaced.getStatus();

                targetSub = UserSubscription.builder()
                        .userId(normalizedUserId)
                        .tier(tier)
                        .status("ACTIVE")
                        .startDate(now)
                        .endDate(now.plusDays(request.getDurationDays()))
                        .autoRenew(false)
                        .updatedByAdminId(principal.adminId())
                        .build();
            }
        } else {
            targetSub = UserSubscription.builder()
                    .userId(normalizedUserId)
                    .tier(tier)
                    .status("ACTIVE")
                    .startDate(now)
                    .endDate(now.plusDays(request.getDurationDays()))
                    .autoRenew(false)
                    .updatedByAdminId(principal.adminId())
                    .build();
        }

        UserSubscription saved = subscriptionRepository.save(targetSub);

        afterCommit(() -> updateRedisTierCache(normalizedUserId, tier.getCode(), saved.getEndDate()));

        Map<String, Object> auditDetails = new LinkedHashMap<>();
        auditDetails.put("tierId", tier.getId());
        auditDetails.put("tierCode", tier.getCode());
        auditDetails.put("addedDays", request.getDurationDays());
        auditDetails.put("reason", request.getReason().trim());
        auditDetails.put("startDate", saved.getStartDate().toString());
        auditDetails.put("endDate", saved.getEndDate().toString());
        auditLogService.logAction(principal.adminId(), "OVERRIDE_USER_TIER", normalizedUserId, auditDetails, principal.clientIp());

        Map<String, Object> eventData = new LinkedHashMap<>();
        eventData.put("userId", normalizedUserId);
        eventData.put("subscriptionId", saved.getId());
        eventData.put("tierId", tier.getId());
        eventData.put("tierCode", tier.getCode());
        eventData.put("tierName", tier.getName());
        eventData.put("status", saved.getStatus());
        eventData.put("autoRenew", saved.getAutoRenew());
        eventData.put("startDate", saved.getStartDate().toString());
        eventData.put("endDate", saved.getEndDate().toString());
        eventData.put("expiresAt", saved.getEndDate().toInstant(ZoneOffset.UTC).toString());
        eventData.put("updatedByAdminId", principal.adminId());
        eventData.put("replacedSubscriptionId", replacedSubscriptionId);
        eventData.put("replacedSubscriptionStatus", replacedSubscriptionStatus);
        eventPublisher.publish(SUBSCRIPTION_EVENTS_TOPIC, "user-" + normalizedUserId, "TIER_OVERRIDDEN", eventData);

        return UserSubscriptionResponse.fromEntity(saved);
    }

    private void updateRedisTierCache(String userId, String tierCode, LocalDateTime endDate) {
        try {
            long expiresAtMillis = endDate.toInstant(ZoneOffset.UTC).toEpochMilli();
            String cacheJson = eventPublisher.toJson(Map.of(
                    "tierCode", tierCode,
                    "expiresAt", expiresAtMillis
            ));
            redisTemplate.opsForValue().set(
                    "user:" + userId + ":tier",
                    cacheJson,
                    Duration.ofSeconds(TIER_CACHE_TTL_SECONDS)
            );
        } catch (Exception ex) {
            log.warn("Failed to update Redis tier cache for user {}", userId);
        }
    }

    private void afterCommit(Runnable action) {
        if (!TransactionSynchronizationManager.isSynchronizationActive()) {
            action.run();
            return;
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() { action.run(); }
        });
    }
}
