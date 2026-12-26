package com.loccoc.admin;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.admin.model.entity.AdminOutboxEvent;
import com.loccoc.admin.model.entity.AuditLog;
import com.loccoc.admin.model.entity.Tier;
import com.loccoc.admin.model.entity.UserSubscription;
import com.loccoc.admin.repository.AuditLogRepository;
import com.loccoc.admin.repository.SystemReportRepository;
import com.loccoc.admin.repository.AdminOutboxEventRepository;
import com.loccoc.admin.repository.TierRepository;
import com.loccoc.admin.repository.UserSubscriptionRepository;
import com.loccoc.admin.service.AdminOutboxScheduler;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;
import org.springframework.http.MediaType;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

import java.math.BigDecimal;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.atLeastOnce;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class AdminServiceIntegrationTest {

    private static final String ADMIN_ID = "11111111-1111-4111-8111-111111111111";
    private static final String USER_ID = "22222222-2222-4222-8222-222222222222";
    private static final String REPORTER_ID = "33333333-3333-4333-8333-333333333333";

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private TierRepository tierRepository;

    @Autowired
    private UserSubscriptionRepository subscriptionRepository;

    @Autowired
    private SystemReportRepository reportRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @MockitoBean
    private StringRedisTemplate redisTemplate;

    @Autowired
    private AdminOutboxEventRepository outboxRepository;

    @Autowired
    private AdminOutboxScheduler outboxScheduler;

    @MockitoBean
    private KafkaTemplate<String, String> kafkaTemplate;

    @SuppressWarnings("unchecked")
    private ValueOperations<String, String> valueOps;

    @BeforeEach
    void setUp() {
        reportRepository.deleteAll();
        auditLogRepository.deleteAll();
        outboxRepository.deleteAll();
        subscriptionRepository.deleteAll();
        tierRepository.deleteAll();

        valueOps = mock(ValueOperations.class);
        when(redisTemplate.opsForValue()).thenReturn(valueOps);
    }

    @Test
    void healthEndpointIsPublic() throws Exception {
        mockMvc.perform(get("/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ok"))
                .andExpect(jsonPath("$.service").value("admin-service"));
    }

    @Test
    void scheduledOutboxRelayPublishesAndMarksEventDelivered() {
        AdminOutboxEvent event = new AdminOutboxEvent();
        event.setEventId(UUID.randomUUID().toString());
        event.setTopic("tier.events");
        event.setEventKey("tier-PRO");
        event.setPayload("{\"eventType\":\"TIER_UPDATED\",\"data\":{}}");
        event.setCreatedAt(LocalDateTime.now());
        event.setAttempts(0);
        outboxRepository.save(event);
        when(kafkaTemplate.send(anyString(), anyString(), anyString()))
                .thenReturn(CompletableFuture.completedFuture(null));

        outboxScheduler.relayPendingEvents();

        AdminOutboxEvent delivered = outboxRepository.findById(event.getEventId()).orElseThrow();
        assertThat(delivered.getDeliveredAt()).isNotNull();
        assertThat(delivered.getAttempts()).isZero();
        verify(kafkaTemplate).send("tier.events", "tier-PRO", event.getPayload());
    }

    @Test
    void adminEndpointsRejectMissingNonUuidAndNonAdminHeaders() throws Exception {
        mockMvc.perform(get("/admin/tiers"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.statusCode").value(401));

        mockMvc.perform(get("/admin/tiers")
                        .header("x-user-id", "1")
                        .header("x-user-role", "admin"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.statusCode").value(401));

        mockMvc.perform(get("/admin/tiers")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "user"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.statusCode").value(403));
    }

    @Test
    void tierLifecycleNormalizesValidatesAndPublishesEvents() throws Exception {
        String createPayload = """
                {
                  "code": "pro",
                  "name": "Goi Pro",
                  "description": "Pro tier",
                  "price": 99000,
                  "durationDays": 30,
                  "limitsJson": "{\\"maxDevices\\":3}",
                  "featuresJson": "[\\"AI_SEARCH\\"]"
                }
                """;

        String responseBody = mockMvc.perform(post("/admin/tiers")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .header("x-forwarded-for", "203.0.113.10, 10.0.0.1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(createPayload))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.data.code").value("PRO"))
                .andExpect(jsonPath("$.data.isActive").value(true))
                .andReturn().getResponse().getContentAsString();

        long tierId = objectMapper.readTree(responseBody).path("data").path("id").asLong();

        mockMvc.perform(post("/admin/tiers")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "ROLE_ADMIN")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(createPayload))
                .andExpect(status().isConflict());

        mockMvc.perform(put("/admin/tiers/" + tierId)
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"price\": -10}"))
                .andExpect(status().isBadRequest());

        mockMvc.perform(delete("/admin/tiers/" + tierId)
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.isActive").value(false));

        List<AuditLog> logs = auditLogRepository.findAll();
        assertThat(logs).hasSize(2);
        assertThat(logs.get(0).getIpAddress()).isEqualTo("203.0.113.10");

        assertThat(outboxRepository.findAll()).anySatisfy(event -> {
            assertThat(event.getTopic()).isEqualTo("tier.events");
            assertThat(event.getEventKey()).isEqualTo("tier-PRO");
        });
    }

    @Test
    void overrideUserTierHandlesUuidExtensionsReplacementsRedisTtlAndSafeJson() throws Exception {
        Tier pro = tierRepository.save(Tier.builder()
                .code("PRO")
                .name("Pro")
                .price(new BigDecimal("99000"))
                .durationDays(30)
                .isActive(true)
                .build());

        Tier vip = tierRepository.save(Tier.builder()
                .code("VIP")
                .name("Vip")
                .price(new BigDecimal("199000"))
                .durationDays(30)
                .isActive(true)
                .build());

        String reasonWithQuotes = "Manual \"gift\" \\ VIP test";
        String firstReq = objectMapper.writeValueAsString(new OverrideReq(pro.getId(), 30, reasonWithQuotes));

        mockMvc.perform(post("/admin/users/" + USER_ID + "/override-tier")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(firstReq))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.userId").value(USER_ID))
                .andExpect(jsonPath("$.data.tier.code").value("PRO"))
                .andExpect(jsonPath("$.data.status").value("ACTIVE"));

        List<AuditLog> logs = auditLogRepository.findAll();
        assertThat(logs).hasSize(1);
        JsonNode detailsNode = parseAuditDetails(logs.get(0).getDetailsJson());
        assertThat(detailsNode.path("reason").asText()).isEqualTo(reasonWithQuotes);

        ArgumentCaptor<String> redisValCaptor = ArgumentCaptor.forClass(String.class);
        verify(valueOps).set(eq("user:" + USER_ID + ":tier"), redisValCaptor.capture(), eq(Duration.ofSeconds(3600)));
        JsonNode redisNode = objectMapper.readTree(redisValCaptor.getValue());
        assertThat(redisNode.path("tierCode").asText()).isEqualTo("PRO");
        assertThat(redisNode.path("expiresAt").asLong()).isGreaterThan(0L);

        String extendReq = objectMapper.writeValueAsString(new OverrideReq(pro.getId(), 15, "Extend"));
        mockMvc.perform(post("/admin/users/" + USER_ID + "/override-tier")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(extendReq))
                .andExpect(status().isOk());

        List<UserSubscription> subsAfterExtend = subscriptionRepository.findByUserIdOrderByCreatedAtDesc(USER_ID);
        assertThat(subsAfterExtend).hasSize(1);
        assertThat(Duration.between(subsAfterExtend.get(0).getStartDate(), subsAfterExtend.get(0).getEndDate()).toDays())
                .isEqualTo(45);

        String switchReq = objectMapper.writeValueAsString(new OverrideReq(vip.getId(), 30, "Upgrade to VIP"));
        mockMvc.perform(post("/admin/users/" + USER_ID + "/override-tier")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(switchReq))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.tier.code").value("VIP"));

        List<UserSubscription> subsAfterSwitch = subscriptionRepository.findByUserIdOrderByCreatedAtDesc(USER_ID);
        assertThat(subsAfterSwitch).hasSize(2);
        assertThat(subsAfterSwitch).extracting(UserSubscription::getStatus)
                .containsExactlyInAnyOrder("ACTIVE", "REPLACED");
    }

    @Test
    void reportsAndAnalyticsWorkWithoutDoubleResolveOrFullTableScanBugs() throws Exception {
        Tier pro = tierRepository.save(Tier.builder()
                .code("PRO")
                .name("Pro")
                .price(new BigDecimal("100000.00"))
                .durationDays(30)
                .isActive(true)
                .build());

        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        subscriptionRepository.save(UserSubscription.builder()
                .userId(USER_ID)
                .tier(pro)
                .status("ACTIVE")
                .startDate(now.minusDays(1))
                .endDate(now.plusDays(29))
                .build());
        subscriptionRepository.save(UserSubscription.builder()
                .userId(UUID.randomUUID().toString())
                .tier(pro)
                .status("ACTIVE")
                .startDate(now.minusDays(40))
                .endDate(now.minusDays(1))
                .build());

        String createReportPayload = """
                {
                  "targetType": "POST",
                  "targetId": "post-abc-123",
                  "reason": "Spam"
                }
                """;

        String reportResp = mockMvc.perform(post("/reports")
                        .header("x-user-id", REPORTER_ID)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(createReportPayload))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.data.status").value("PENDING"))
                .andExpect(jsonPath("$.data.reporterId").value(REPORTER_ID))
                .andReturn().getResponse().getContentAsString();

        long reportId = objectMapper.readTree(reportResp).path("data").path("id").asLong();

        String resolvePayload = """
                {
                  "status": "RESOLVED",
                  "actionTaken": "DELETE_POST",
                  "adminNote": "Removed \\"spam\\" content"
                }
                """;

        mockMvc.perform(put("/admin/reports/" + reportId + "/resolve")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(resolvePayload))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.status").value("RESOLVED"));

        mockMvc.perform(put("/admin/reports/" + reportId + "/resolve")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(resolvePayload))
                .andExpect(status().isConflict());

        List<AuditLog> logs = auditLogRepository.findAll();
        assertThat(logs).hasSize(1);
        assertThat(logs.get(0).getTargetUserId()).isNull();
        assertThat(parseAuditDetails(logs.get(0).getDetailsJson()).path("targetId").asText())
                .isEqualTo("post-abc-123");

        mockMvc.perform(get("/admin/reports/overview")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.activeSubscriptions").value(1))
                .andExpect(jsonPath("$.data.estimatedMonthlyRevenue").value(100000.0))
                .andExpect(jsonPath("$.data.pendingReports").value(0));

        mockMvc.perform(get("/admin/reports/tiers-distribution")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data[0].tierCode").value("PRO"))
                .andExpect(jsonPath("$.data[0].userCount").value(1))
                .andExpect(jsonPath("$.data[0].percentage").value(100.0));
    }

    private JsonNode parseAuditDetails(String raw) throws Exception {
        JsonNode node = objectMapper.readTree(raw);
        return node.isTextual() ? objectMapper.readTree(node.asText()) : node;
    }

    private record OverrideReq(Long tierId, Integer durationDays, String reason) {
    }
}
