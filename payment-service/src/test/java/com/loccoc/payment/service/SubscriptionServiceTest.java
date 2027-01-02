package com.loccoc.payment.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.SubscriptionCycle;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.model.entity.PaymentOutboxEvent;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import com.loccoc.payment.repository.SubscriptionCycleRepository;
import com.loccoc.payment.repository.SubscriptionUserLockRepository;
import com.loccoc.payment.repository.TierRepository;
import com.loccoc.payment.repository.UserSubscriptionRepository;
import com.loccoc.payment.repository.PaymentOutboxEventRepository;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;

import java.math.BigDecimal;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.List;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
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
    private PaymentOutboxEventRepository outboxRepository;

    @Test
    void listsLegacyProAsGoldUsingThePaymentCatalogPrice() {
        Tier pro = Tier.builder()
                .id(2L).code("PRO").name("Pro").price(new BigDecimal("1000"))
                .durationDays(30).isActive(true).build();
        Tier vip = Tier.builder()
                .id(3L).code("VIP").name("VIP").price(new BigDecimal("2000"))
                .durationDays(30).isActive(true).build();
        when(tierRepository.findByIsActiveTrueAndCodeIn(eq(List.of("GOLD", "PRO", "VIP"))))
                .thenReturn(List.of(vip, pro));
        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                outboxRepository, redisTemplate, new ObjectMapper()
        );

        List<SubscriptionService.Plan> plans = service.availablePlans();

        assertThat(plans).extracting(SubscriptionService.Plan::code).containsExactly("GOLD", "VIP");
        assertThat(plans.get(0).price()).isEqualTo(1000);
    }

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
                outboxRepository,
                redisTemplate,
                new ObjectMapper()
        );
        service.processPaymentWebhook(123L, 1999L, "bank-ref", "SUCCESS");

        ArgumentCaptor<PaymentOutboxEvent> outboxCaptor = ArgumentCaptor.forClass(PaymentOutboxEvent.class);
        verify(outboxRepository).save(outboxCaptor.capture());
        JsonNode event = new ObjectMapper().readTree(outboxCaptor.getValue().getPayload());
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
                outboxRepository, redisTemplate, new ObjectMapper()
        );
        service.processPaymentWebhook(123L, 1999L, "bank-ref", "SUCCESS");
        service.processPaymentWebhook(123L, 1999L, "bank-ref", "SUCCESS");

        verify(subscriptionRepository, times(1)).save(any(UserSubscription.class));
        verify(outboxRepository, times(1)).save(any(PaymentOutboxEvent.class));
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
                outboxRepository, redisTemplate, new ObjectMapper()
        );

        assertThatThrownBy(() -> service.processPaymentWebhook(123L, 1998L, "bank-ref", "SUCCESS"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("Payment amount does not match the recorded order");

        assertThat(transaction.getStatus()).isEqualTo("PENDING");
        verify(paymentRepository, never()).save(any(PaymentTransaction.class));
        verifyNoInteractions(
                subscriptionRepository, tierRepository, cycleRepository, userLockRepository, outboxRepository, redisTemplate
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
                outboxRepository, redisTemplate, new ObjectMapper()
        );

        service.processPaymentWebhook(123L, 1999L, "failed-ref", "FAILED");
        service.processPaymentWebhook(124L, 1999L, "cancelled-ref", "CANCELLED");

        assertThat(failed.getStatus()).isEqualTo("FAILED");
        assertThat(cancelled.getStatus()).isEqualTo("CANCELLED");
        verify(paymentRepository, times(2)).save(any(PaymentTransaction.class));
        verifyNoInteractions(
                subscriptionRepository, tierRepository, cycleRepository, userLockRepository, outboxRepository, redisTemplate
        );
    }

    @Test
    void processesVerifiedSuccessThatArrivesAfterLocalExpiry() {
        PaymentTransaction transaction = PaymentTransaction.builder()
                .orderCode(125L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("1999.00"))
                .status("FAILED")
                .build();
        Tier tier = Tier.builder().id(4L).code("PRO").name("Professional").durationDays(30).build();
        when(paymentRepository.findByOrderCodeForUpdate(125L)).thenReturn(Optional.of(transaction));
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of());
        when(subscriptionRepository.save(any(UserSubscription.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                outboxRepository, redisTemplate, new ObjectMapper()
        );
        service.processPaymentWebhook(125L, 1999L, "late-bank-ref", "SUCCESS");

        assertThat(transaction.getStatus()).isEqualTo("SUCCESS");
        assertThat(transaction.getPaymentReference()).isEqualTo("late-bank-ref");
        verify(subscriptionRepository).save(any(UserSubscription.class));
        verify(cycleRepository).save(any(SubscriptionCycle.class));
    }

    @Test
    void processesVerifiedSuccessReceivedAfterCancellationRace() {
        PaymentTransaction transaction = PaymentTransaction.builder()
                .orderCode(126L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("1999.00"))
                .status("CANCELLED")
                .build();
        Tier tier = Tier.builder().id(4L).code("PRO").name("Professional").durationDays(30).build();
        when(paymentRepository.findByOrderCodeForUpdate(126L)).thenReturn(Optional.of(transaction));
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of());
        when(subscriptionRepository.save(any(UserSubscription.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                outboxRepository, redisTemplate, new ObjectMapper()
        );
        service.processPaymentWebhook(126L, 1999L, "late-bank-ref", "SUCCESS");

        assertThat(transaction.getStatus()).isEqualTo("SUCCESS");
        verify(subscriptionRepository).save(any(UserSubscription.class));
        verify(cycleRepository).save(any(SubscriptionCycle.class));
    }

    @Test
    void activatesNewTierAndSchedulesUnusedCurrentTierTimeAfterIt() {
        LocalDateTime before = LocalDateTime.now(ZoneOffset.UTC);
        LocalDateTime currentEnd = before.plusDays(10);
        Tier vip = Tier.builder().id(5L).code("VIP").name("VIP").durationDays(30).build();
        UserSubscription previous = UserSubscription.builder()
                .id(10L)
                .userId(USER_ID)
                .tier(Tier.builder().id(4L).code("PRO").build())
                .status("ACTIVE")
                .startDate(before.minusDays(20))
                .endDate(currentEnd)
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
                outboxRepository, redisTemplate, new ObjectMapper()
        );
        service.processPaymentWebhook(456L, 4999L, "vip-ref", "SUCCESS");

        UserSubscription upgraded = newActiveSubscription.get();
        assertThat(previous.getStatus()).isEqualTo("SCHEDULED");
        assertThat(previous.getStartDate()).isEqualTo(upgraded.getEndDate());
        assertThat(previous.getEndDate()).isEqualTo(
                upgraded.getEndDate().plus(Duration.between(upgraded.getStartDate(), currentEnd))
        );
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
    void activatesTheNextPaidTierAfterCurrentTierExpiresAndPreservesItsFullRemainingDuration() throws Exception {
        LocalDateTime before = LocalDateTime.now(ZoneOffset.UTC);
        Tier vip = Tier.builder().id(5L).code("VIP").name("VIP").build();
        Tier pro = Tier.builder().id(4L).code("PRO").name("PRO").build();
        UserSubscription expiredVip = UserSubscription.builder()
                .id(10L)
                .userId(USER_ID)
                .tier(vip)
                .status("ACTIVE")
                .startDate(before.minusDays(30))
                .endDate(before.minusDays(1))
                .build();
        UserSubscription scheduledPro = UserSubscription.builder()
                .id(11L)
                .userId(USER_ID)
                .tier(pro)
                .status("SCHEDULED")
                .startDate(before.minusDays(2))
                .endDate(before.plusDays(28))
                .build();
        when(subscriptionRepository.findByStatusAndEndDateBeforeOrderByEndDateAsc(
                eq("ACTIVE"), any(LocalDateTime.class), any()))
                .thenReturn(List.of(expiredVip));
        when(subscriptionRepository.findByStatusAndStartDateLessThanEqualOrderByStartDateAsc(
                eq("SCHEDULED"), any(LocalDateTime.class), any()))
                .thenReturn(List.of(scheduledPro));
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of(expiredVip));
        when(subscriptionRepository.findByUserIdAndStatusOrderByStartDateForUpdate(USER_ID, "SCHEDULED"))
                .thenReturn(List.of(scheduledPro));
        when(subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                eq(USER_ID), eq("ACTIVE"), any(LocalDateTime.class)))
                .thenReturn(Optional.of(scheduledPro));
        when(subscriptionRepository.save(any(UserSubscription.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                outboxRepository, redisTemplate, new ObjectMapper()
        );
        assertThat(service.expireDueSubscriptions()).isEqualTo(1);

        assertThat(expiredVip.getStatus()).isEqualTo("EXPIRED");
        assertThat(scheduledPro.getStatus()).isEqualTo("ACTIVE");
        assertThat(scheduledPro.getStartDate()).isAfterOrEqualTo(before);
        assertThat(scheduledPro.getEndDate()).isEqualTo(scheduledPro.getStartDate().plusDays(30));

        ArgumentCaptor<PaymentOutboxEvent> outboxCaptor = ArgumentCaptor.forClass(PaymentOutboxEvent.class);
        verify(outboxRepository, times(2)).save(outboxCaptor.capture());
        JsonNode expirationEvent = new ObjectMapper().readTree(outboxCaptor.getAllValues().get(0).getPayload());
        JsonNode activationEvent = new ObjectMapper().readTree(outboxCaptor.getAllValues().get(1).getPayload());
        assertThat(expirationEvent.path("eventType").asText()).isEqualTo("SUBSCRIPTION_EXPIRED");
        assertThat(activationEvent.path("eventType").asText()).isEqualTo("TIER_UPGRADED");
        assertThat(activationEvent.path("data").path("tierCode").asText()).isEqualTo("PRO");
        verify(valueOperations).set(
                eq("user:" + USER_ID + ":tier"),
                org.mockito.ArgumentMatchers.contains("\"tierCode\":\"PRO\""),
                eq(Duration.ofSeconds(3600))
        );
    }

    @Test
    void subscriptionHistoryAdvancesDueEntitlementsBeforeReturning() {
        LocalDateTime before = LocalDateTime.now(ZoneOffset.UTC);
        Tier vip = Tier.builder().id(5L).code("VIP").name("VIP").build();
        Tier pro = Tier.builder().id(4L).code("PRO").name("PRO").build();
        UserSubscription expiredVip = UserSubscription.builder()
                .id(10L).userId(USER_ID).tier(vip).status("ACTIVE")
                .startDate(before.minusDays(30)).endDate(before.minusDays(1)).build();
        UserSubscription scheduledPro = UserSubscription.builder()
                .id(11L).userId(USER_ID).tier(pro).status("SCHEDULED")
                .startDate(before.minusDays(2)).endDate(before.plusDays(28)).build();
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of(expiredVip));
        when(subscriptionRepository.findByUserIdAndStatusOrderByStartDateForUpdate(USER_ID, "SCHEDULED"))
                .thenReturn(List.of(scheduledPro));
        when(subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                eq(USER_ID), eq("ACTIVE"), any(LocalDateTime.class)))
                .thenReturn(Optional.of(scheduledPro));
        when(subscriptionRepository.findByUserId(USER_ID))
                .thenAnswer(invocation -> List.of(expiredVip, scheduledPro));
        when(subscriptionRepository.save(any(UserSubscription.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                outboxRepository, redisTemplate, new ObjectMapper()
        );

        List<UserSubscription> history = service.getUserSubscriptions(USER_ID);

        assertThat(history).containsExactly(expiredVip, scheduledPro);
        assertThat(expiredVip.getStatus()).isEqualTo("EXPIRED");
        assertThat(scheduledPro.getStatus()).isEqualTo("ACTIVE");
        verify(userLockRepository).lockUser(USER_ID);
    }

    @Test
    void subscriptionHistoryPrioritizesVipAndRetainsBothPaidProPeriods() throws Exception {
        LocalDateTime before = LocalDateTime.now(ZoneOffset.UTC);
        Tier pro = Tier.builder().id(4L).code("PRO").name("Pro").build();
        Tier vip = Tier.builder().id(5L).code("VIP").name("VIP").build();
        UserSubscription newestPro = UserSubscription.builder()
                .id(13L).userId(USER_ID).tier(pro).status("ACTIVE")
                .startDate(before.minusSeconds(30))
                .endDate(before.plusDays(30).minusSeconds(30))
                .createdAt(before.plusSeconds(2))
                .build();
        UserSubscription vipScheduled = UserSubscription.builder()
                .id(12L).userId(USER_ID).tier(vip).status("SCHEDULED")
                .startDate(newestPro.getEndDate())
                .endDate(newestPro.getEndDate().plusDays(30))
                .createdAt(before.plusSeconds(1))
                .build();
        UserSubscription firstPro = UserSubscription.builder()
                .id(10L).userId(USER_ID).tier(pro).status("SCHEDULED")
                .startDate(vipScheduled.getEndDate())
                .endDate(vipScheduled.getEndDate().plusDays(30))
                .createdAt(before.minusDays(30))
                .build();
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of(newestPro));
        when(subscriptionRepository.findByUserIdAndStatusOrderByStartDateForUpdate(USER_ID, "SCHEDULED"))
                .thenReturn(List.of(vipScheduled, firstPro));
        when(subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                eq(USER_ID), eq("ACTIVE"), any(LocalDateTime.class)))
                .thenReturn(Optional.of(vipScheduled));
        when(subscriptionRepository.findByUserId(USER_ID))
                .thenReturn(List.of(newestPro, vipScheduled, firstPro));
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                outboxRepository, redisTemplate, new ObjectMapper()
        );

        service.getUserSubscriptions(USER_ID);

        assertThat(vipScheduled.getStatus()).isEqualTo("ACTIVE");
        assertThat(vipScheduled.getStartDate()).isAfterOrEqualTo(before);
        assertThat(vipScheduled.getEndDate()).isEqualTo(vipScheduled.getStartDate().plusDays(30));
        assertThat(firstPro.getStatus()).isEqualTo("SCHEDULED");
        assertThat(firstPro.getStartDate()).isEqualTo(vipScheduled.getEndDate());
        assertThat(firstPro.getEndDate()).isEqualTo(firstPro.getStartDate().plusDays(30));
        assertThat(newestPro.getStatus()).isEqualTo("SCHEDULED");
        assertThat(newestPro.getStartDate()).isEqualTo(firstPro.getEndDate());
        assertThat(Duration.between(newestPro.getStartDate(), newestPro.getEndDate()))
                .isGreaterThan(Duration.ofDays(29));

        ArgumentCaptor<PaymentOutboxEvent> outboxCaptor = ArgumentCaptor.forClass(PaymentOutboxEvent.class);
        verify(outboxRepository).save(outboxCaptor.capture());
        JsonNode event = new ObjectMapper().readTree(outboxCaptor.getValue().getPayload());
        assertThat(event.path("eventType").asText()).isEqualTo("TIER_UPGRADED");
        assertThat(event.path("data").path("tierCode").asText()).isEqualTo("VIP");
    }

    @Test
    void purchasingProWhileVipIsActiveKeepsVipActiveAndSchedulesPro() throws Exception {
        LocalDateTime before = LocalDateTime.now(ZoneOffset.UTC);
        Tier vipTier = Tier.builder().id(5L).code("VIP").name("VIP").durationDays(30).build();
        Tier proTier = Tier.builder().id(4L).code("PRO").name("Pro").durationDays(30).build();
        UserSubscription activeVip = UserSubscription.builder()
                .id(12L).userId(USER_ID).tier(vipTier).status("ACTIVE")
                .startDate(before).endDate(before.plusDays(30)).build();
        PaymentTransaction transaction = PaymentTransaction.builder()
                .orderCode(789L).userId(USER_ID).tierId(4L)
                .amount(new BigDecimal("49000.00")).status("PENDING").build();
        when(paymentRepository.findByOrderCodeForUpdate(789L)).thenReturn(Optional.of(transaction));
        when(tierRepository.findById(4L)).thenReturn(Optional.of(proTier));
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of(activeVip));
        when(subscriptionRepository.findByUserIdAndStatusOrderByStartDateForUpdate(USER_ID, "SCHEDULED"))
                .thenReturn(List.of());
        when(subscriptionRepository.save(any(UserSubscription.class))).thenAnswer(invocation -> {
            UserSubscription saved = invocation.getArgument(0);
            if (saved.getId() == null) saved.setId(13L);
            return saved;
        });
        when(subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                eq(USER_ID), eq("ACTIVE"), any(LocalDateTime.class)))
                .thenReturn(Optional.of(activeVip));
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                outboxRepository, redisTemplate, new ObjectMapper()
        );

        service.processPaymentWebhook(789L, 49000L, "pro-ref", "SUCCESS");

        ArgumentCaptor<UserSubscription> subscriptionCaptor = ArgumentCaptor.forClass(UserSubscription.class);
        verify(subscriptionRepository).save(subscriptionCaptor.capture());
        UserSubscription purchasedPro = subscriptionCaptor.getValue();
        assertThat(purchasedPro.getTier()).isSameAs(proTier);
        assertThat(purchasedPro.getStatus()).isEqualTo("SCHEDULED");
        assertThat(activeVip.getStatus()).isEqualTo("ACTIVE");
        assertThat(purchasedPro.getStartDate()).isEqualTo(activeVip.getEndDate());

        ArgumentCaptor<PaymentOutboxEvent> outboxCaptor = ArgumentCaptor.forClass(PaymentOutboxEvent.class);
        verify(outboxRepository).save(outboxCaptor.capture());
        JsonNode event = new ObjectMapper().readTree(outboxCaptor.getValue().getPayload());
        assertThat(event.path("data").path("tierCode").asText()).isEqualTo("VIP");
        assertThat(event.path("data").path("status").asText()).isEqualTo("ACTIVE");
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
                outboxRepository, redisTemplate, new ObjectMapper()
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
        when(subscriptionRepository.findByUserIdAndStatusForUpdate(USER_ID, "ACTIVE"))
                .thenReturn(List.of(expired));
        when(subscriptionRepository.findByUserIdAndStatusOrderByStartDateForUpdate(USER_ID, "SCHEDULED"))
                .thenReturn(List.of());
        when(subscriptionRepository.save(expired)).thenReturn(expired);
        when(subscriptionRepository.findFirstByUserIdAndStatusAndEndDateAfterOrderByCreatedAtDesc(
                eq(USER_ID), eq("ACTIVE"), any(LocalDateTime.class)))
                .thenReturn(Optional.empty());

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository, tierRepository, paymentRepository, cycleRepository, userLockRepository,
                outboxRepository, redisTemplate, new ObjectMapper()
        );
        assertThat(service.expireDueSubscriptions()).isEqualTo(1);

        assertThat(expired.getStatus()).isEqualTo("EXPIRED");
        verify(redisTemplate).delete("user:" + USER_ID + ":tier");
        ArgumentCaptor<PaymentOutboxEvent> outboxCaptor = ArgumentCaptor.forClass(PaymentOutboxEvent.class);
        verify(outboxRepository).save(outboxCaptor.capture());
        JsonNode event = new ObjectMapper().readTree(outboxCaptor.getValue().getPayload());
        assertThat(event.path("eventType").asText()).isEqualTo("SUBSCRIPTION_EXPIRED");
        assertThat(event.path("data").path("subscriptionId").asLong()).isEqualTo(10L);
    }
}
