package com.loccoc.payment.service;

import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.exception.PaymentProviderException;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import com.loccoc.payment.repository.TierRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.test.util.ReflectionTestUtils;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import vn.payos.PayOS;

import java.math.BigDecimal;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class PayOSPaymentServiceTest {

    private static final String USER_ID = "11111111-1111-4111-8111-111111111111";

    @Mock
    private PayOS payOS;
    @Mock
    private TierRepository tierRepository;
    @Mock
    private PaymentTransactionRepository paymentRepository;
    @Mock
    private OrderCodeGenerator orderCodeGenerator;
    @Mock
    private PaymentTransactionWriter transactionWriter;

    private PayOSPaymentService service;

    @BeforeEach
    void setUp() {
        service = new PayOSPaymentService(
                payOS,
                tierRepository,
                paymentRepository,
                orderCodeGenerator,
                transactionWriter
        );
        ReflectionTestUtils.setField(service, "returnUrl", "https://example.test/return");
        ReflectionTestUtils.setField(service, "cancelUrl", "https://example.test/cancel");
    }

    @ParameterizedTest
    @CsvSource({"0.00", "-0.01"})
    void rejectsNonpositiveTierBeforeAllocatingOrderOrCallingPayOS(String price) {
        Tier freeTier = Tier.builder()
                .id(1L)
                .code("FREE")
                .price(new BigDecimal(price))
                .isActive(true)
                .build();
        when(tierRepository.findById(1L)).thenReturn(Optional.of(freeTier));

        assertThatThrownBy(() -> service.createCheckout(USER_ID, 1L, "free-checkout"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("price greater than zero");

        verifyNoInteractions(orderCodeGenerator, transactionWriter, payOS);
    }

    @Test
    void includesEveryActiveTierInCatalogIncludingFreeTiers() {
        Tier freeTier = Tier.builder().id(1L).code("FREE").price(BigDecimal.ZERO).isActive(true).build();
        Tier proTier = Tier.builder().id(4L).code("PRO").price(new BigDecimal("1000")).isActive(true).build();
        when(tierRepository.findByIsActiveTrueOrderByPriceAsc()).thenReturn(java.util.List.of(freeTier, proTier));

        var tiers = service.getAvailableTiers(USER_ID);

        assertThat(tiers).extracting("code").containsExactly("FREE", "PRO");
        verify(tierRepository).findByIsActiveTrueOrderByPriceAsc();
    }

    @Test
    void persistsFailedStateThroughSeparateWriterWhenPayOSThrows() {
        Tier tier = Tier.builder()
                .id(4L)
                .code("PRO")
                .name("Professional")
                .price(new BigDecimal("1000.00"))
                .durationDays(30)
                .isActive(true)
                .build();
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("1000.00"))
                .status("PENDING")
                .build();
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(paymentRepository.findByUserIdAndIdempotencyKey(USER_ID, "checkout-1"))
                .thenReturn(Optional.empty());
        when(orderCodeGenerator.nextOrderCode()).thenReturn(42L);
        when(transactionWriter.createPending(42L, USER_ID, "checkout-1", 4L, new BigDecimal("1000")))
                .thenReturn(pending);
        when(payOS.paymentRequests()).thenThrow(new IllegalStateException("provider unavailable"));

        assertThatThrownBy(() -> service.createCheckout(USER_ID, 4L, "checkout-1"))
                .isInstanceOf(PaymentProviderException.class)
                .hasMessage("Failed to initiate payment with PayOS");

        verify(transactionWriter).markFailed(8L);
    }
}
