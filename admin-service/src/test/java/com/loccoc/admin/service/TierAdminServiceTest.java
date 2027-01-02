package com.loccoc.admin.service;

import com.loccoc.admin.exception.ConflictException;
import com.loccoc.admin.model.dto.CreateTierRequest;
import com.loccoc.admin.model.dto.TierResponse;
import com.loccoc.admin.model.dto.UpdateTierRequest;
import com.loccoc.admin.model.entity.Tier;
import com.loccoc.admin.repository.TierRepository;
import com.loccoc.admin.security.AdminPrincipal;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.redis.core.StringRedisTemplate;

import jakarta.validation.Validation;
import jakarta.validation.Validator;
import jakarta.validation.ValidatorFactory;
import java.math.BigDecimal;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class TierAdminServiceTest {

    private static final AdminPrincipal ADMIN =
            new AdminPrincipal("2d7a364e-3c33-4a46-9551-e4d6fbb6c69a", "admin", "203.0.113.7");

    @Mock
    private TierRepository tierRepository;
    @Mock
    private AuditLogService auditLogService;
    @Mock
    private AdminEventPublisher eventPublisher;
    @Mock
    private StringRedisTemplate redisTemplate;

    private TierAdminService service;

    @BeforeEach
    void setUp() {
        service = new TierAdminService(tierRepository, auditLogService, eventPublisher, redisTemplate);
    }

    @Test
    void filtersActiveAndInactiveTiersAndReturnsAllWhenFilterIsMissing() {
        Tier active = tier(1L, true);
        when(tierRepository.findByIsActive(true)).thenReturn(List.of(active));
        when(tierRepository.findByIsActive(false)).thenReturn(List.of(tier(2L, false)));
        when(tierRepository.findAll()).thenReturn(List.of(active, tier(2L, false)));

        assertThat(service.getAllTiers(true)).extracting(TierResponse::getId).containsExactly(1L);
        assertThat(service.getAllTiers(false)).extracting(TierResponse::getId).containsExactly(2L);
        assertThat(service.getAllTiers(null)).extracting(TierResponse::getId).containsExactly(1L, 2L);
    }

    @Test
    @SuppressWarnings("unchecked")
    void republishesCurrentTierSnapshotsForPaymentCatalogAtStartup() {
        Tier pro = Tier.builder()
                .id(4L)
                .code("PRO")
                .name("Gói Pro")
                .price(new BigDecimal("49000"))
                .durationDays(30)
                .isActive(true)
                .build();
        Tier vip = Tier.builder()
                .id(5L)
                .code("VIP")
                .name("Gói VIP")
                .price(new BigDecimal("89000"))
                .durationDays(30)
                .isActive(true)
                .build();
        when(tierRepository.findAll()).thenReturn(List.of(pro, vip));

        service.publishCatalogSnapshot();

        ArgumentCaptor<Map<String, Object>> eventData = ArgumentCaptor.forClass(Map.class);
        verify(eventPublisher).publish(
                eq("tier.events"), eq("tier-catalog"), eq("TIER_CATALOG_SNAPSHOT"), eventData.capture());
        List<Map<String, Object>> snapshots = (List<Map<String, Object>>) eventData.getValue().get("tiers");
        assertThat(snapshots)
                .extracting(tier -> tier.get("code"))
                .containsExactly("PRO", "VIP");
        assertThat(snapshots)
                .extracting(tier -> tier.get("price"))
                .containsExactly(new BigDecimal("49000"), new BigDecimal("89000"));
    }

    @Test
    @SuppressWarnings("unchecked")
    void createsNormalizedTierAndAuditsEvictsCacheAndPublishesFullSnapshot() {
        CreateTierRequest request = new CreateTierRequest();
        request.setCode(" pro_plus ");
        request.setName(" Pro Plus ");
        request.setPrice(new BigDecimal("19.99"));
        request.setDurationDays(30);
        request.setLimitsJson("{\"max_devices\":3}");
        request.setFeaturesJson("[\"priority_support\"]");
        when(tierRepository.existsByCodeIgnoreCase("PRO_PLUS")).thenReturn(false);
        when(tierRepository.save(any(Tier.class))).thenAnswer(invocation -> {
            Tier saved = invocation.getArgument(0);
            saved.setId(42L);
            return saved;
        });

        TierResponse result = service.createTier(ADMIN, request);

        assertThat(result.getCode()).isEqualTo("PRO_PLUS");
        assertThat(result.getName()).isEqualTo("Pro Plus");
        assertThat(result.getIsActive()).isTrue();
        verify(auditLogService).logAction(
                eq(ADMIN.adminId()), eq("CREATE_TIER"), isNull(), anyMap(), eq(ADMIN.clientIp()));
        verify(redisTemplate).delete("tiers:catalog");
        ArgumentCaptor<Map<String, Object>> eventData = ArgumentCaptor.forClass(Map.class);
        verify(eventPublisher).publish(eq("tier.events"), eq("tier-PRO_PLUS"), eq("TIER_CREATED"), eventData.capture());
        assertThat(eventData.getValue())
                .containsEntry("id", 42L)
                .containsEntry("code", "PRO_PLUS")
                .containsEntry("limitsJson", "{\"max_devices\":3}")
                .containsEntry("featuresJson", "[\"priority_support\"]")
                .containsEntry("isActive", true);
    }

    @Test
    void rejectsDuplicateTierCodeWithoutRegardToCaseBeforePersisting() {
        CreateTierRequest request = new CreateTierRequest();
        request.setCode(" pRo ");
        when(tierRepository.existsByCodeIgnoreCase("PRO")).thenReturn(true);

        assertThatThrownBy(() -> service.createTier(ADMIN, request))
                .isInstanceOf(ConflictException.class);
        verify(tierRepository).existsByCodeIgnoreCase("PRO");
        verify(tierRepository, never()).save(any());
        verifyNoInteractions(auditLogService, eventPublisher, redisTemplate);
    }

    @Test
    void requestDtosValidateRequiredAndPartialUpdateFields() {
        try (ValidatorFactory factory = Validation.buildDefaultValidatorFactory()) {
            Validator validator = factory.getValidator();
            CreateTierRequest create = new CreateTierRequest();
            create.setCode(" pro ");
            create.setName("Pro");
            create.setPrice(BigDecimal.ZERO);
            create.setDurationDays(1);
            assertThat(validator.validate(create)).isEmpty();
            assertThat(create.getCode()).isEqualTo("pro");

            create.setCode("P");
            assertThat(validator.validate(create))
                    .extracting(violation -> violation.getPropertyPath().toString())
                    .contains("code");

            UpdateTierRequest update = new UpdateTierRequest();
            update.setName("   ");
            update.setPrice(new BigDecimal("-0.01"));
            update.setDurationDays(0);
            assertThat(validator.validate(update))
                    .extracting(violation -> violation.getPropertyPath().toString())
                    .contains("name", "price", "durationDays");
        }
    }

    @Test
    void rejectsInvalidJsonBeforePersistingOrEmittingSideEffects() {
        CreateTierRequest request = new CreateTierRequest();
        request.setCode("PRO");
        request.setName("Pro");
        request.setPrice(BigDecimal.ZERO);
        request.setDurationDays(30);
        request.setLimitsJson("{invalid}");
        when(tierRepository.existsByCodeIgnoreCase("PRO")).thenReturn(false);
        doThrow(new IllegalArgumentException("limitsJson must be valid JSON"))
                .when(eventPublisher).validateJsonStringIfPresent("{invalid}", "limitsJson");

        assertThatThrownBy(() -> service.createTier(ADMIN, request))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("limitsJson must be valid JSON");
        verify(tierRepository, never()).save(any());
        verifyNoInteractions(auditLogService, redisTemplate);
        verify(eventPublisher, never()).publish(anyString(), anyString(), anyString(), anyMap());
    }

    @Test
    void updateCanDeactivateTierUsingDeactivationAuditAndEvent() {
        Tier current = tier(42L, true);
        when(tierRepository.findById(42L)).thenReturn(Optional.of(current));
        when(tierRepository.save(current)).thenReturn(current);
        UpdateTierRequest request = new UpdateTierRequest();
        request.setIsActive(false);

        TierResponse result = service.updateTier(ADMIN, 42L, request);

        assertThat(result.getIsActive()).isFalse();
        verify(auditLogService).logAction(
                eq(ADMIN.adminId()), eq("DEACTIVATE_TIER"), isNull(), anyMap(), eq(ADMIN.clientIp()));
        verify(eventPublisher).publish(eq("tier.events"), eq("tier-PRO"), eq("TIER_DEACTIVATED"), anyMap());
        verify(redisTemplate).delete("tiers:catalog");
    }

    @Test
    void updateEvictsTierCatalogAndPublishesUpdatedSnapshot() {
        Tier current = tier(42L, true);
        when(tierRepository.findById(42L)).thenReturn(Optional.of(current));
        when(tierRepository.save(current)).thenReturn(current);
        UpdateTierRequest request = new UpdateTierRequest();
        request.setName("Pro Plus");

        service.updateTier(ADMIN, 42L, request);

        verify(redisTemplate).delete("tiers:catalog");
        verify(eventPublisher).publish(eq("tier.events"), eq("tier-PRO"), eq("TIER_UPDATED"), argThat(data ->
                data.get("id").equals(42L) && data.get("name").equals("Pro Plus")));
    }

    @Test
    void noOpUpdateDoesNotWriteAuditPublishOrEvictCache() {
        Tier current = tier(42L, true);
        when(tierRepository.findById(42L)).thenReturn(Optional.of(current));

        service.updateTier(ADMIN, 42L, new UpdateTierRequest());

        verify(tierRepository, never()).save(any());
        verifyNoInteractions(auditLogService, redisTemplate);
        verify(eventPublisher).validateJsonStringIfPresent(null, "limitsJson");
        verify(eventPublisher).validateJsonStringIfPresent(null, "featuresJson");
        verify(eventPublisher, never()).publish(anyString(), anyString(), anyString(), anyMap());
    }

    @Test
    void softDeleteIsIdempotentForAlreadyInactiveTier() {
        when(tierRepository.findById(42L)).thenReturn(Optional.of(tier(42L, false)));

        TierResponse result = service.deactivateTier(ADMIN, 42L);

        assertThat(result.getIsActive()).isFalse();
        verify(tierRepository, never()).save(any());
        verifyNoInteractions(auditLogService, eventPublisher, redisTemplate);
    }

    private Tier tier(Long id, boolean active) {
        return Tier.builder()
                .id(id)
                .code(id == 1L || id == 42L ? "PRO" : "FREE")
                .name(id == 1L || id == 42L ? "Pro" : "Free")
                .price(BigDecimal.ZERO)
                .durationDays(30)
                .isActive(active)
                .build();
    }
}
