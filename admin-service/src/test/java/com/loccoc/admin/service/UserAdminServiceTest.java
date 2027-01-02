package com.loccoc.admin.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.admin.exception.UnauthorizedException;
import com.loccoc.admin.model.dto.OverrideTierRequest;
import com.loccoc.admin.model.dto.UserAdminQuery;
import com.loccoc.admin.model.entity.AuditLog;
import com.loccoc.admin.model.entity.Tier;
import com.loccoc.admin.model.entity.AdminOutboxEvent;
import com.loccoc.admin.repository.AdminOutboxEventRepository;
import com.loccoc.admin.model.entity.UserSubscription;
import com.loccoc.admin.repository.AuditLogRepository;
import com.loccoc.admin.repository.TierRepository;
import com.loccoc.admin.repository.UserSubscriptionRepository;
import com.loccoc.admin.security.AdminPrincipal;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.data.domain.Page;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class UserAdminServiceTest {

    private static final String USER_ID = "11111111-1111-4111-8111-111111111111";
    private static final String ADMIN_ID = "22222222-2222-4222-8222-222222222222";

    @Mock
    private UserSubscriptionRepository subscriptionRepository;
    @Mock
    private AuditLogRepository auditLogRepository;
    @Mock
    private TierRepository tierRepository;
    @Mock
    private AuditLogService auditLogService;
    @Mock
    private StringRedisTemplate redisTemplate;
    @Mock
    private ValueOperations<String, String> valueOperations;
    @Mock
    private AdminEventPublisher eventPublisher;
    @Mock
    private UserDirectoryClient userDirectoryClient;
    @Mock
    private AdminOutboxEventRepository outboxRepository;

    private UserAdminService service;

    @BeforeEach
    void setUp() {
        service = new UserAdminService(
                subscriptionRepository,
                tierRepository,
                auditLogService,
                redisTemplate,
                eventPublisher,
                userDirectoryClient
        );
    }

    @Test
    void listsProjectedUsersAndForwardsTheBearerToken() {
        UserAdminQuery query = new UserAdminQuery();
        query.setPage(0);
        query.setSize(20);
        query.setStatus("BANNED");
        UserDirectoryClient.DirectoryUser user = new UserDirectoryClient.DirectoryUser(
                USER_ID, "user@example.com", "sample", "Sample User", null, null,
                "suspended", "user", "PRO", "Pro", Instant.parse("2025-01-01T00:00:00Z"),
                Instant.parse("2030-01-01T00:00:00Z")
        );
        when(userDirectoryClient.listUsers(query, "Bearer token"))
                .thenReturn(new UserDirectoryClient.DirectoryPage(List.of(user), 1, 1, 20));

        Page<?> page = service.listUsers(query, "Bearer token");

        assertThat(page.getTotalElements()).isEqualTo(1);
        assertThat(page.getContent()).singleElement().satisfies(item -> {
            var response = (com.loccoc.admin.model.dto.UserAdminResponse) item;
            assertThat(response.getId()).isEqualTo(USER_ID);
            assertThat(response.getStatus()).isEqualTo("BANNED");
            assertThat(response.getCurrentTierCode()).isEqualTo("PRO");
        });
        verify(userDirectoryClient).listUsers(query, "Bearer token");
    }

    @Test
    void requiresBearerTokenForDirectoryRequests() {
        assertThatThrownBy(() -> service.listUsers(new UserAdminQuery(), null))
                .isInstanceOf(UnauthorizedException.class);
    }

    @Test
    void overridesSubscriptionWithJsonCacheTtlAndSynchronizationEvent() throws Exception {
        Tier tier = Tier.builder()
                .id(4L)
                .code("PRO")
                .name("Professional")
                .isActive(true)
                .build();
        LocalDateTime expiresAt = LocalDateTime.now().plusDays(30);
        UserSubscription existing = UserSubscription.builder()
                .id(17L)
                .userId(USER_ID)
                .tier(tier)
                .status("ACTIVE")
                .startDate(LocalDateTime.now().minusDays(1))
                .endDate(expiresAt)
                .autoRenew(false)
                .build();
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(subscriptionRepository.findFirstByUserIdAndStatusOrderByCreatedAtDesc(USER_ID, "ACTIVE"))
                .thenReturn(Optional.of(existing));
        when(subscriptionRepository.save(any(UserSubscription.class))).thenAnswer(invocation -> {
            UserSubscription saved = invocation.getArgument(0);
            saved.setId(17L);
            return saved;
        });
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);
        when(eventPublisher.toJson(any())).thenAnswer(invocation ->
                new ObjectMapper().writeValueAsString(invocation.getArgument(0)));

        OverrideTierRequest request = new OverrideTierRequest();
        request.setTierId(4L);
        request.setDurationDays(10);
        request.setReason("manual \"review\" at C:\\temp\\file\napproved");
        service.overrideUserTier(new AdminPrincipal(ADMIN_ID, "admin", "127.0.0.1"), USER_ID, request);

        ArgumentCaptor<String> cacheValue = ArgumentCaptor.forClass(String.class);
        verify(valueOperations).set(eq("user:" + USER_ID + ":tier"), cacheValue.capture(), eq(Duration.ofSeconds(3600)));
        assertThat(new ObjectMapper().readTree(cacheValue.getValue()).path("tierCode").asText()).isEqualTo("PRO");
        verify(eventPublisher).publish(eq("subscription.events"), eq("user-" + USER_ID),
                eq("TIER_OVERRIDDEN"), any(Map.class));
        verify(auditLogService).logAction(eq(ADMIN_ID), eq("OVERRIDE_USER_TIER"), eq(USER_ID), any(Map.class), eq("127.0.0.1"));
    }

    @Test
    void serializesOverrideAuditDetailsSafelyAndWritesJsonCacheWithOneHourTtl() throws Exception {
        ObjectMapper objectMapper = new ObjectMapper();
        AdminEventPublisher realEventPublisher = new AdminEventPublisher(outboxRepository, objectMapper);
        AuditLogService realAuditLogService = new AuditLogService(auditLogRepository, realEventPublisher);
        UserAdminService isolatedService = new UserAdminService(
                subscriptionRepository,
                tierRepository,
                realAuditLogService,
                redisTemplate,
                realEventPublisher,
                userDirectoryClient
        );
        Tier tier = Tier.builder()
                .id(4L)
                .code("PRO")
                .name("Professional")
                .isActive(true)
                .build();
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(subscriptionRepository.save(any(UserSubscription.class))).thenAnswer(invocation -> {
            UserSubscription saved = invocation.getArgument(0);
            saved.setId(18L);
            return saved;
        });
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);

        String reason = "manual \"review\" at C:\\temp\\file\napproved";
        OverrideTierRequest request = new OverrideTierRequest();
        request.setTierId(4L);
        request.setDurationDays(30);
        request.setReason(reason);

        isolatedService.overrideUserTier(
                new AdminPrincipal(ADMIN_ID, "admin", "127.0.0.1"),
                USER_ID,
                request
        );

        ArgumentCaptor<AuditLog> auditCaptor = ArgumentCaptor.forClass(AuditLog.class);
        verify(auditLogRepository).save(auditCaptor.capture());
        Map<?, ?> details = objectMapper.readValue(auditCaptor.getValue().getDetailsJson(), Map.class);
        assertThat(details.get("reason")).isEqualTo(reason);

        ArgumentCaptor<String> cacheValue = ArgumentCaptor.forClass(String.class);
        verify(valueOperations).set(
                eq("user:" + USER_ID + ":tier"),
                cacheValue.capture(),
                eq(Duration.ofSeconds(3600))
        );
        assertThat(objectMapper.readTree(cacheValue.getValue()).path("tierCode").asText()).isEqualTo("PRO");
        assertThat(objectMapper.readTree(cacheValue.getValue()).path("expiresAt").isNumber()).isTrue();
        verify(outboxRepository).save(any(AdminOutboxEvent.class));
    }
}
