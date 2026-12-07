package com.loccoc.payment.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.repository.PaymentTransactionRepository;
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
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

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
                .amount(new BigDecimal("19.99"))
                .status("PENDING")
                .build();
        Tier tier = Tier.builder()
                .id(4L)
                .code("PRO")
                .name("Professional")
                .durationDays(30)
                .isActive(true)
                .build();
        when(paymentRepository.findByOrderCode(123L)).thenReturn(Optional.of(transaction));
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(subscriptionRepository.findFirstByUserIdAndStatusOrderByCreatedAtDesc(USER_ID, "ACTIVE"))
                .thenReturn(Optional.empty());
        when(subscriptionRepository.save(any(UserSubscription.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        when(redisTemplate.opsForValue()).thenReturn(valueOperations);

        SubscriptionService service = new SubscriptionService(
                subscriptionRepository,
                tierRepository,
                paymentRepository,
                redisTemplate,
                kafkaTemplate,
                new ObjectMapper()
        );
        service.processSuccessfulPayment(123L, "bank-ref");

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
    }
}
