package com.loccoc.payment.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.repository.UserSubscriptionRepository;
import com.loccoc.payment.repository.TierRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.jdbc.core.JdbcTemplate;

import java.math.BigDecimal;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class TierCatalogEventConsumerTest {

    private static final String USER_ID = "11111111-1111-4111-8111-111111111111";

    @Mock
    private TierRepository tierRepository;
    @Mock
    private JdbcTemplate jdbcTemplate;
    @Mock
    private UserSubscriptionRepository subscriptionRepository;
    @Mock
    private SubscriptionService subscriptionService;

    private TierCatalogEventConsumer consumer;

    @BeforeEach
    void setUp() {
        consumer = new TierCatalogEventConsumer(
                new ObjectMapper(), tierRepository, subscriptionRepository, subscriptionService, jdbcTemplate
        );
    }

    @Test
    void insertsTierSnapshotFromAdminEvent() throws Exception {
        when(tierRepository.existsById(42L)).thenReturn(false);
        when(tierRepository.findByCode("PRO")).thenReturn(Optional.empty());
        when(jdbcTemplate.update(anyString(), any(Object[].class))).thenReturn(1);

        consumer.consume(event("TIER_CREATED", tierData(42L, true)));

        ArgumentCaptor<Object[]> arguments = ArgumentCaptor.forClass(Object[].class);
        verify(jdbcTemplate).update(contains("INSERT INTO tiers"), arguments.capture());
        assertThat(arguments.getValue()).containsExactly(
                42L, "PRO", "Pro", null, new BigDecimal("19.99"),
                30, "{\"max_devices\":3}", "[\"priority_support\"]", true);
    }

    @Test
    void updatesTierSnapshotAndAppliesDeactivation() throws Exception {
        when(tierRepository.existsById(42L)).thenReturn(true);
        when(subscriptionRepository.findDistinctActiveUserIdsByTierId(42L)).thenReturn(List.of(USER_ID));
        when(jdbcTemplate.update(anyString(), any(Object[].class))).thenReturn(1);

        consumer.consume(event("TIER_DEACTIVATED", tierData(42L, false)));

        ArgumentCaptor<Object[]> arguments = ArgumentCaptor.forClass(Object[].class);
        verify(jdbcTemplate).update(contains("UPDATE tiers"), arguments.capture());
        assertThat(arguments.getValue()[7]).isEqualTo(false);
        assertThat(arguments.getValue()[8]).isEqualTo(42L);
        verify(subscriptionService).refreshUserTierCacheAfterCommit(USER_ID);
    }

    @Test
    void deactivatesPaymentOnlyTiersWhenReconcilingAdminCatalogSnapshot() throws Exception {
        Tier pro = Tier.builder().id(42L).code("PRO").isActive(true).build();
        Tier enterprise = Tier.builder().id(99L).code("ENTERPRISE").isActive(true).build();
        when(tierRepository.existsById(42L)).thenReturn(true);
        when(tierRepository.findAll()).thenReturn(List.of(pro, enterprise));
        when(jdbcTemplate.update(anyString(), any(Object[].class))).thenReturn(1);

        consumer.consume(event(
                "TIER_CATALOG_SNAPSHOT",
                Map.of("tiers", List.of(tierData(42L, true)))
        ));

        ArgumentCaptor<Object[]> arguments = ArgumentCaptor.forClass(Object[].class);
        verify(jdbcTemplate).update(contains("WHERE id = ? AND is_active = TRUE"), arguments.capture());
        assertThat(arguments.getValue()).containsExactly(99L);
    }

    @Test
    void rejectsUnsupportedEventWithoutWriting() throws Exception {
        assertThatThrownBy(() -> consumer.consume(event("USER_UPDATED", tierData(42L, true))))
                .isInstanceOf(IllegalArgumentException.class);
        verifyNoInteractions(tierRepository, subscriptionRepository, subscriptionService, jdbcTemplate);
    }

    private String event(String eventType, Map<String, Object> data) throws Exception {
        return new ObjectMapper().writeValueAsString(Map.of("eventType", eventType, "data", data));
    }

    private Map<String, Object> tierData(Long id, boolean active) {
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("id", id);
        data.put("code", "PRO");
        data.put("name", "Pro");
        data.put("description", null);
        data.put("price", new BigDecimal("19.99"));
        data.put("durationDays", 30);
        data.put("limitsJson", "{\"max_devices\":3}");
        data.put("featuresJson", "[\"priority_support\"]");
        data.put("isActive", active);
        return data;
    }
}
