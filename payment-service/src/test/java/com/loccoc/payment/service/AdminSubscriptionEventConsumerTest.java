package com.loccoc.payment.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.repository.SubscriptionUserLockRepository;
import com.loccoc.payment.repository.TierRepository;
import com.loccoc.payment.repository.UserSubscriptionRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class AdminSubscriptionEventConsumerTest {

    private static final String USER_ID = "11111111-1111-4111-8111-111111111111";
    private static final String ADMIN_ID = "22222222-2222-4222-8222-222222222222";

    @Mock
    private TierRepository tierRepository;
    @Mock
    private UserSubscriptionRepository subscriptionRepository;
    @Mock
    private SubscriptionUserLockRepository userLockRepository;
    @Mock
    private SubscriptionService subscriptionService;

    private AdminSubscriptionEventConsumer consumer;

    @BeforeEach
    void setUp() {
        consumer = new AdminSubscriptionEventConsumer(
                new ObjectMapper(), tierRepository, subscriptionRepository, userLockRepository, subscriptionService
        );
    }

    @Test
    void idempotentlyUpsertsAdminSubscriptionAndReplacesPreviousActiveRow() throws Exception {
        Tier tier = Tier.builder().id(4L).code("PRO").name("Professional").build();
        UserSubscription previous = new UserSubscription();
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(subscriptionRepository.findByAdminSubscriptionId(17L)).thenReturn(Optional.empty());
        when(subscriptionRepository.findByAdminSubscriptionId(12L)).thenReturn(Optional.of(previous));
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE")).thenReturn(List.of());

        consumer.consume(event(payloadData()));

        assertThat(previous.getStatus()).isEqualTo("REPLACED");
        ArgumentCaptor<UserSubscription> captor = ArgumentCaptor.forClass(UserSubscription.class);
        verify(subscriptionRepository, times(2)).save(captor.capture());
        UserSubscription saved = captor.getAllValues().get(1);
        assertThat(saved.getAdminSubscriptionId()).isEqualTo(17L);
        assertThat(saved.getUserId()).isEqualTo(USER_ID);
        assertThat(saved.getTier()).isSameAs(tier);
        assertThat(saved.getStatus()).isEqualTo("ACTIVE");
        assertThat(saved.getUpdatedByAdminId()).isEqualTo(ADMIN_ID);
        verify(userLockRepository).lockUser(USER_ID);
        verify(subscriptionService).refreshUserTierCacheAfterCommit(USER_ID);
    }

    @Test
    void ignoresOtherSubscriptionEventTypes() throws Exception {
        consumer.consume("{\"eventType\":\"TIER_UPGRADED\"}");
        verifyNoInteractions(tierRepository, subscriptionRepository, userLockRepository, subscriptionService);
    }

    @Test
    void rejectsNonUuidUserId() throws Exception {
        Map<String, Object> data = payloadData();
        data.put("userId", "7");
        assertThatThrownBy(() -> consumer.consume(event(data)))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("UUID");
        verifyNoInteractions(tierRepository, subscriptionRepository, userLockRepository, subscriptionService);
    }

    private Map<String, Object> payloadData() {
        return new java.util.LinkedHashMap<>(Map.of(
                "subscriptionId", 17L,
                "userId", USER_ID,
                "tierId", 4L,
                "status", "ACTIVE",
                "autoRenew", false,
                "startDate", "2025-01-01T00:00:00",
                "endDate", "2025-02-01T00:00:00",
                "updatedByAdminId", ADMIN_ID,
                "replacedSubscriptionId", 12L,
                "replacedSubscriptionStatus", "REPLACED"
        ));
    }

    private String event(Map<String, Object> data) throws Exception {
        return new ObjectMapper().writeValueAsString(Map.of("eventType", "TIER_OVERRIDDEN", "data", data));
    }
}
