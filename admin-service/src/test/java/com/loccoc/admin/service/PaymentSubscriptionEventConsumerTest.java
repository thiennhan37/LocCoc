package com.loccoc.admin.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.admin.model.entity.Tier;
import com.loccoc.admin.model.entity.UserSubscription;
import com.loccoc.admin.repository.TierRepository;
import com.loccoc.admin.repository.UserSubscriptionRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class PaymentSubscriptionEventConsumerTest {

    private static final String USER_ID = "11111111-1111-4111-8111-111111111111";

    @Mock
    private TierRepository tierRepository;
    @Mock
    private UserSubscriptionRepository subscriptionRepository;

    private PaymentSubscriptionEventConsumer consumer;

    @BeforeEach
    void setUp() {
        consumer = new PaymentSubscriptionEventConsumer(
                new ObjectMapper(), tierRepository, subscriptionRepository);
    }

    @Test
    void createsPaymentReadModelAndReplacesPreviousActiveSubscription() {
        UserSubscription previous = UserSubscription.builder()
                .userId(USER_ID)
                .status("ACTIVE")
                .startDate(LocalDateTime.parse("2026-11-01T10:00:00"))
                .endDate(LocalDateTime.parse("2026-12-01T10:00:00"))
                .build();
        when(tierRepository.findByCode("VIP")).thenReturn(Optional.of(Tier.builder()
                .code("VIP")
                .name("VIP")
                .price(new BigDecimal("89000"))
                .durationDays(30)
                .isActive(true)
                .build()));
        when(subscriptionRepository.findByPaymentSubscriptionId(902L)).thenReturn(Optional.empty());
        when(subscriptionRepository.findByUserIdAndStatus(USER_ID, "ACTIVE")).thenReturn(List.of(previous));

        consumer.consume(upgradeEvent(902, "VIP"));

        assertThat(previous.getStatus()).isEqualTo("REPLACED");
        verify(subscriptionRepository).saveAll(List.of(previous));
        org.mockito.ArgumentCaptor<UserSubscription> saved =
                org.mockito.ArgumentCaptor.forClass(UserSubscription.class);
        verify(subscriptionRepository).save(saved.capture());
        assertThat(saved.getValue().getPaymentSubscriptionId()).isEqualTo(902L);
        assertThat(saved.getValue().getUserId()).isEqualTo(USER_ID);
        assertThat(saved.getValue().getTier().getCode()).isEqualTo("VIP");
        assertThat(saved.getValue().getStatus()).isEqualTo("ACTIVE");
        assertThat(saved.getValue().getEndDate()).isEqualTo(LocalDateTime.parse("2027-01-01T10:00:00"));
    }

    @Test
    void redeliveredUpgradeUpdatesTheSamePaymentSubscription() {
        UserSubscription existing = UserSubscription.builder()
                .userId(USER_ID)
                .paymentSubscriptionId(902L)
                .status("ACTIVE")
                .build();
        when(tierRepository.findByCode("VIP")).thenReturn(Optional.of(Tier.builder()
                .code("VIP")
                .name("VIP")
                .price(new BigDecimal("89000"))
                .durationDays(30)
                .isActive(true)
                .build()));
        when(subscriptionRepository.findByPaymentSubscriptionId(902L)).thenReturn(Optional.of(existing));
        when(subscriptionRepository.findByUserIdAndStatus(USER_ID, "ACTIVE")).thenReturn(List.of(existing));

        String event = upgradeEvent(902, "VIP");
        consumer.consume(event);
        consumer.consume(event);

        verify(subscriptionRepository, org.mockito.Mockito.times(2)).save(existing);
        verify(subscriptionRepository, never()).saveAll(anyList());
        assertThat(existing.getPaymentSubscriptionId()).isEqualTo(902L);
        assertThat(existing.getEndDate()).isEqualTo(LocalDateTime.parse("2027-01-01T10:00:00"));
    }

    @Test
    void expiresOnlyTheMatchingPaymentSubscription() {
        UserSubscription existing = UserSubscription.builder()
                .userId(USER_ID)
                .paymentSubscriptionId(902L)
                .status("ACTIVE")
                .build();
        when(subscriptionRepository.findByPaymentSubscriptionId(902L)).thenReturn(Optional.of(existing));

        consumer.consume("""
                {"eventType":"SUBSCRIPTION_EXPIRED","data":{
                  "subscriptionId":902,"userId":"%s","status":"EXPIRED"
                }}
                """.formatted(USER_ID));

        assertThat(existing.getStatus()).isEqualTo("EXPIRED");
        verify(subscriptionRepository).save(existing);
    }

    @Test
    void ignoresEventsOwnedByOtherConsumers() {
        consumer.consume("""
                {"eventType":"TIER_OVERRIDDEN","data":{"subscriptionId":902}}
                """);

        verify(tierRepository, never()).findByCode(org.mockito.ArgumentMatchers.anyString());
        verify(subscriptionRepository, never()).findByPaymentSubscriptionId(org.mockito.ArgumentMatchers.any());
    }

    private String upgradeEvent(long subscriptionId, String tierCode) {
        return """
                {"eventType":"TIER_UPGRADED","data":{
                  "subscriptionId":%d,
                  "userId":"%s",
                  "tierCode":"%s",
                  "status":"ACTIVE",
                  "autoRenew":false,
                  "startDate":"2026-12-02T10:00:00",
                  "endDate":"2027-01-01T10:00:00"
                }}
                """.formatted(subscriptionId, USER_ID, tierCode);
    }
}
