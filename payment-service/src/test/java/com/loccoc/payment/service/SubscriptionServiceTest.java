package com.loccoc.payment.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.SubscriptionCycle;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import com.loccoc.payment.repository.SubscriptionCycleRepository;
import com.loccoc.payment.repository.SubscriptionUserLockRepository;
import com.loccoc.payment.repository.TierRepository;
import com.loccoc.payment.repository.UserSubscriptionRepository;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;
import org.springframework.kafka.core.KafkaTemplate;

import java.math.BigDecimal;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.List;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.when;
import static org.mockito.Mockito.never;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@ExtendWith(MockitoExtension.class)
class SubscriptionServiceTest {

    private static final String USER_ID = "11111111-1111-4111-8111-111111111111";

    @Mock
    private UserSubscriptionRepository subscriptionRepository;
    @Mock
    private TierRepository tierRepository;
    @Mock
    private PaymentTransactionRepository paymentRepository;
    @Mock
    private SubscriptionCycleRepository cycleRepository;
    @Mock
    private SubscriptionUserLockRepository userLockRepository;
    @Mock
    private StringRedisTemplate redisTemplate;
    @Mock
    private ValueOperations<String, String> valueOperations;
    @Mock
    private KafkaTemplate<String, String> kafkaTemplate;

    @Test
    void publishesObjectMapperEnvelopeAndCachesTierAsJsonWithTtl() throws Exception {
        PaymentTransaction transaction = PaymentTransaction.builder()
                .orderCode(123L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("1999.00"))
                .status("PENDING")
                .build();
        Tier tier = Tier.builder()
                .id(4L)
                .code("PRO")
                .name("Professional")
                .durationDays(30)
                .isActive(true)
                .build();
        when(paymentRepository.findByOrderCodeForUpdate(123L)).thenReturn(Optional.of(transaction));
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of());
        when(subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                eq(USER_ID), eq("ACTIVE"), any(LocalDateTime.class)))
                .thenReturn(Optional.of(UserSubscription.builder()
                        .tier(tier)
                        .endDate(LocalDateTime.now(ZoneOffset.UTC).plusDays(30))
                        .build()));
        when(subscriptionRepository.save(any(UserSubscription.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository,
                tierRepository,
                paymentRepository,
                cycleRepository,
                userLockRepository,
                redisTemplate,
                kafkaTemplate,
                new ObjectMapper()
        );
        service.processPaymentWebhook(123L, 1999L, "bank-ref", "SUCCESS");

        ArgumentCaptor<String> eventPayload = ArgumentCaptor.forClass(String.class);
        verify(kafkaTemplate).send(eq("subscription.events"), eq("user-" + USER_ID), eventPayload.capture());
        JsonNode event = new ObjectMapper().readTree(eventPayload.getValue());
        assertThat(event.path("eventType").asText()).isEqualTo("TIER_UPGRADED");
        assertThat(event.path("data").path("userId").asText()).isEqualTo(USER_ID);
        assertThat(event.path("data").path("tierCode").asText()).isEqualTo("PRO");
        assertThat(event.path("data").path("expiresAt").asText()).isNotBlank();

        ArgumentCaptor<String> cacheValue = ArgumentCaptor.forClass(String.class);
        verify(valueOperations).set(eq("user:" + USER_ID + ":tier"), cacheValue.capture(), eq(Duration.ofSeconds(3600)));
        assertThat(new ObjectMapper().readTree(cacheValue.getValue()).path("tierCode").asText()).isEqualTo("PRO");
        ArgumentCaptor<SubscriptionCycle> cycleCaptor = ArgumentCaptor.forClass(SubscriptionCycle.class);
        verify(cycleRepository).save(cycleCaptor.capture());
        assertThat(cycleCaptor.getValue().getOrderCode()).isEqualTo(123L);
        assertThat(cycleCaptor.getValue().getTierId()).isEqualTo(4L);
    }

    @Test
    void duplicateSuccessfulWebhookDoesNotRenewSubscriptionTwice() {
        PaymentTransaction transaction = PaymentTransaction.builder()
                .orderCode(123L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("1999.00"))
                .status("PENDING")
                .build();
        Tier tier = Tier.builder().id(4L).code("PRO").name("Professional").durationDays(30).build();
        when(paymentRepository.findByOrderCodeForUpdate(123L)).thenReturn(Optional.of(transaction));
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of());
        when(subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                eq(USER_ID), eq("ACTIVE"), any(LocalDateTime.class)))
                .thenReturn(Optional.of(UserSubscription.builder()
                        .tier(tier)
                        .endDate(LocalDateTime.now(ZoneOffset.UTC).plusDays(30))
                        .build()));
        when(subscriptionRepository.save(any(UserSubscription.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                redisTemplate, kafkaTemplate, new ObjectMapper()
        );
        service.processPaymentWebhook(123L, 1999L, "bank-ref", "SUCCESS");
        service.processPaymentWebhook(123L, 1999L, "bank-ref", "SUCCESS");

        verify(subscriptionRepository, times(1)).save(any(UserSubscription.class));
        verify(kafkaTemplate, times(1)).send(eq("subscription.events"), eq("user-" + USER_ID), anyString());
    }

    @Test
    void rejectsWebhookAmountMismatchBeforeUpdatingPaymentOrSubscription() {
        PaymentTransaction transaction = PaymentTransaction.builder()
                .orderCode(123L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("1999.00"))
                .status("PENDING")
                .build();
        when(paymentRepository.findByOrderCodeForUpdate(123L)).thenReturn(Optional.of(transaction));
        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                redisTemplate, kafkaTemplate, new ObjectMapper()
        );

        assertThatThrownBy(() -> service.processPaymentWebhook(123L, 1998L, "bank-ref", "SUCCESS"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("Payment amount does not match the recorded order");

        assertThat(transaction.getStatus()).isEqualTo("PENDING");
        verify(paymentRepository, never()).save(any(PaymentTransaction.class));
        verifyNoInteractions(
                subscriptionRepository, tierRepository, cycleRepository, userLockRepository, redisTemplate, kafkaTemplate
        );
    }

    @Test
    void persistsFailedAndCancelledStatusesWithoutGrantingSubscription() {
        PaymentTransaction failed = PaymentTransaction.builder()
                .orderCode(123L).userId(USER_ID).tierId(4L).amount(new BigDecimal("1999.00")).status("PENDING").build();
        PaymentTransaction cancelled = PaymentTransaction.builder()
                .orderCode(124L).userId(USER_ID).tierId(4L).amount(new BigDecimal("1999.00")).status("PENDING").build();
        when(paymentRepository.findByOrderCodeForUpdate(123L)).thenReturn(Optional.of(failed));
        when(paymentRepository.findByOrderCodeForUpdate(124L)).thenReturn(Optional.of(cancelled));
        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                redisTemplate, kafkaTemplate, new ObjectMapper()
        );

        service.processPaymentWebhook(123L, 1999L, "failed-ref", "FAILED");
        service.processPaymentWebhook(124L, 1999L, "cancelled-ref", "CANCELLED");

        assertThat(failed.getStatus()).isEqualTo("FAILED");
        assertThat(cancelled.getStatus()).isEqualTo("CANCELLED");
        verify(paymentRepository, times(2)).save(any(PaymentTransaction.class));
        verifyNoInteractions(
                subscriptionRepository, tierRepository, cycleRepository, userLockRepository, redisTemplate, kafkaTemplate
        );
    }

    @Test
    void replacesDifferentActiveTierAndStartsASeparatePaidCycle() {
        LocalDateTime before = LocalDateTime.now(ZoneOffset.UTC);
        Tier vip = Tier.builder().id(5L).code("VIP").name("VIP").durationDays(30).build();
        UserSubscription previous = UserSubscription.builder()
                .id(10L)
                .userId(USER_ID)
                .tier(Tier.builder().id(4L).code("PRO").build())
                .status("ACTIVE")
                .startDate(before.minusDays(20))
                .endDate(before.plusDays(10))
                .build();
        PaymentTransaction transaction = PaymentTransaction.builder()
                .orderCode(456L).userId(USER_ID).tierId(5L)
                .amount(new BigDecimal("4999.00")).status("PENDING").build();
        AtomicReference<UserSubscription> newActiveSubscription = new AtomicReference<>();
        when(paymentRepository.findByOrderCodeForUpdate(456L)).thenReturn(Optional.of(transaction));
        when(tierRepository.findById(5L)).thenReturn(Optional.of(vip));
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of(previous));
        when(subscriptionRepository.save(any(UserSubscription.class))).thenAnswer(invocation -> {
            UserSubscription saved = invocation.getArgument(0);
            saved.setId(11L);
            newActiveSubscription.set(saved);
            return saved;
        });
        when(subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                eq(USER_ID), eq("ACTIVE"), any(LocalDateTime.class)))
                .thenAnswer(invocation -> Optional.ofNullable(newActiveSubscription.get()));
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                redisTemplate, kafkaTemplate, new ObjectMapper()
        );
        service.processPaymentWebhook(456L, 4999L, "vip-ref", "SUCCESS");

        UserSubscription upgraded = newActiveSubscription.get();
        assertThat(previous.getStatus()).isEqualTo("REPLACED");
        assertThat(upgraded.getTier()).isSameAs(vip);
        assertThat(upgraded.getStatus()).isEqualTo("ACTIVE");
        assertThat(upgraded.getStartDate()).isAfterOrEqualTo(before);
        assertThat(upgraded.getEndDate()).isEqualTo(upgraded.getStartDate().plusDays(30));

        ArgumentCaptor<SubscriptionCycle> cycleCaptor = ArgumentCaptor.forClass(SubscriptionCycle.class);
        verify(cycleRepository).save(cycleCaptor.capture());
        assertThat(cycleCaptor.getValue().getCycleStart()).isEqualTo(upgraded.getStartDate());
        assertThat(cycleCaptor.getValue().getCycleEnd()).isEqualTo(upgraded.getEndDate());
    }

    @Test
    void renewsSameTierFromCurrentEndDateAndPreservesSubscriptionStart() {
        LocalDateTime originalStart = LocalDateTime.now(ZoneOffset.UTC).minusDays(20);
        LocalDateTime currentEnd = LocalDateTime.now(ZoneOffset.UTC).plusDays(10);
        Tier pro = Tier.builder().id(4L).code("PRO").name("Professional").durationDays(30).build();
        UserSubscription active = UserSubscription.builder()
                .id(10L).userId(USER_ID).tier(pro).status("ACTIVE")
                .startDate(originalStart).endDate(currentEnd).build();
        PaymentTransaction transaction = PaymentTransaction.builder()
                .orderCode(457L).userId(USER_ID).tierId(4L)
                .amount(new BigDecimal("1999.00")).status("PENDING").build();
        when(paymentRepository.findByOrderCodeForUpdate(457L)).thenReturn(Optional.of(transaction));
        when(tierRepository.findById(4L)).thenReturn(Optional.of(pro));
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of(active));
        when(subscriptionRepository.save(any(UserSubscription.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        when(subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                eq(USER_ID), eq("ACTIVE"), any(LocalDateTime.class)))
                .thenReturn(Optional.of(active));
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                redisTemplate, kafkaTemplate, new ObjectMapper()
        );
        service.processPaymentWebhook(457L, 1999L, "renewal-ref", "SUCCESS");

        assertThat(active.getStartDate()).isEqualTo(originalStart);
        assertThat(active.getEndDate()).isEqualTo(currentEnd.plusDays(30));
        ArgumentCaptor<SubscriptionCycle> cycleCaptor = ArgumentCaptor.forClass(SubscriptionCycle.class);
        verify(cycleRepository).save(cycleCaptor.capture());
        assertThat(cycleCaptor.getValue().getCycleStart()).isEqualTo(currentEnd);
        assertThat(cycleCaptor.getValue().getCycleEnd()).isEqualTo(currentEnd.plusDays(30));
    }

    @Test
    void expiresOnlyDueSubscriptionsAndPublishesAfterStateChange() throws Exception {
        Tier pro = Tier.builder().id(4L).code("PRO").name("Professional").build();
        UserSubscription expired = UserSubscription.builder()
                .id(10L).userId(USER_ID).tier(pro).status("ACTIVE")
                .startDate(LocalDateTime.now(ZoneOffset.UTC).minusDays(40))
                .endDate(LocalDateTime.now(ZoneOffset.UTC).minusDays(1))
                .build();
        when(subscriptionRepository.findByStatusAndEndDateBeforeOrderByEndDateAsc(
                eq("ACTIVE"), any(LocalDateTime.class), any()))
                .thenReturn(List.of(expired));
        when(subscriptionRepository.findByIdForUpdate(10L)).thenReturn(Optional.of(expired));
        when(subscriptionRepository.save(expired)).thenReturn(expired);
        when(subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                eq(USER_ID), eq("ACTIVE"), any(LocalDateTime.class)))
                .thenReturn(Optional.empty());

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                redisTemplate, kafkaTemplate, new ObjectMapper()
        );
        assertThat(service.expireDueSubscriptions()).isEqualTo(1);

        assertThat(expired.getStatus()).isEqualTo("EXPIRED");
        verify(redisTemplate).delete("user:" + USER_ID + ":tier");
        ArgumentCaptor<String> eventPayload = ArgumentCaptor.forClass(String.class);
        verify(kafkaTemplate).send(eq("subscription.events"), eq("user-" + USER_ID), eventPayload.capture());
        JsonNode event = new ObjectMapper().readTree(eventPayload.getValue());
        assertThat(event.path("eventType").asText()).isEqualTo("SUBSCRIPTION_EXPIRED");
        assertThat(event.path("data").path("subscriptionId").asLong()).isEqualTo(10L);
    }
}
