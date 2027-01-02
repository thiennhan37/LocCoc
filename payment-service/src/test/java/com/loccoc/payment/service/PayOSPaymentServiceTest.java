package com.loccoc.payment.service;

import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.exception.PaymentProviderException;
import com.loccoc.payment.repository.PaymentCheckoutAttemptRepository;
import com.loccoc.payment.repository.PaymentCheckoutUserLockRepository;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import com.loccoc.payment.repository.TierRepository;
import vn.payos.model.v2.paymentRequests.CreatePaymentLinkRequest;
import vn.payos.model.v2.paymentRequests.CreatePaymentLinkResponse;
import vn.payos.model.v2.paymentRequests.PaymentLink;
import vn.payos.model.v2.paymentRequests.PaymentLinkStatus;
import vn.payos.model.v2.paymentRequests.Transaction;
import vn.payos.service.blocking.v2.paymentRequests.PaymentRequestsService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.test.util.ReflectionTestUtils;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import vn.payos.PayOS;

import java.math.BigDecimal;
import java.time.Duration;
import java.time.Instant;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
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
    private PaymentCheckoutAttemptRepository checkoutAttemptRepository;
    @Mock
    private PaymentCheckoutUserLockRepository checkoutUserLockRepository;
    @Mock
    private OrderCodeGenerator orderCodeGenerator;
    @Mock
    private PaymentTransactionWriter transactionWriter;
    @Mock
    private SubscriptionService subscriptionService;

    private PayOSPaymentService service;

    @BeforeEach
    void setUp() {
        service = new PayOSPaymentService(
                payOS,
                tierRepository,
                paymentRepository,
                checkoutAttemptRepository,
                checkoutUserLockRepository,
                orderCodeGenerator,
                transactionWriter,
                subscriptionService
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
    void currentReturnsTheLatestCheckoutWithItsDisplayTierAndProviderStatus() {
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("1000.00"))
                .status("PENDING")
                .provider("PAYOS")
                .checkoutUrl("https://pay.payos.vn/web/example")
                .expiresAt(Instant.now().plusSeconds(300))
                .build();
        Tier proTier = Tier.builder()
                .id(4L)
                .code("PRO")
                .name("Pro")
                .price(new BigDecimal("1000"))
                .durationDays(30)
                .isActive(true)
                .build();
        PaymentLink providerLink = new PaymentLink();
        providerLink.setOrderCode(42L);
        providerLink.setStatus(PaymentLinkStatus.PENDING);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(paymentRepository.findFirstByUserIdOrderByIdDesc(USER_ID)).thenReturn(Optional.of(pending));
        when(paymentRepository.findById(8L)).thenReturn(Optional.of(pending));
        when(tierRepository.findById(4L)).thenReturn(Optional.of(proTier));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(providerLink);

        var current = service.current(USER_ID).orElseThrow();

        assertThat(current.getOrderCode()).isEqualTo(42L);
        assertThat(current.getTierCode()).isEqualTo("GOLD");
        assertThat(current.getStatus()).isEqualTo("PENDING");
        assertThat(current.getCheckoutUrl()).isEqualTo("https://pay.payos.vn/web/example");
    }

    @Test
    void manuallyVerifiesPaidPayOSLinkAndActivatesOwnedPendingPayment() {
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("1000.00"))
                .status("PENDING")
                .provider("PAYOS")
                .build();
        PaymentLink paidLink = new PaymentLink();
        paidLink.setOrderCode(42L);
        paidLink.setAmount(1000L);
        paidLink.setAmountPaid(1000L);
        paidLink.setStatus(PaymentLinkStatus.PAID);
        Transaction providerTransaction = new Transaction();
        providerTransaction.setReference("bank-ref");
        paidLink.setTransactions(java.util.List.of(providerTransaction));
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(paymentRepository.findByOrderCodeAndUserId(42L, USER_ID))
                .thenReturn(Optional.of(pending));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(paidLink);
        doAnswer(invocation -> {
            pending.setStatus("SUCCESS");
            pending.setPaymentReference("bank-ref");
            return null;
        }).when(subscriptionService).processPaymentWebhook(42L, 1000L, "bank-ref", "SUCCESS");

        var result = service.getPayment(42L, USER_ID, false, true);

        assertThat(result.orElseThrow().status()).isEqualTo("SUCCESS");
        verify(subscriptionService).processPaymentWebhook(42L, 1000L, "bank-ref", "SUCCESS");
    }

    @Test
    void doesNotReconcileAmountMismatchedPayOSPayment() {
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("1000.00"))
                .status("PENDING")
                .provider("PAYOS")
                .build();
        when(paymentRepository.findByOrderCodeAndUserId(42L, USER_ID))
                .thenReturn(Optional.of(pending));
        PaymentLink mismatchedLink = new PaymentLink();
        mismatchedLink.setOrderCode(42L);
        mismatchedLink.setAmount(1000L);
        mismatchedLink.setAmountPaid(999L);
        mismatchedLink.setStatus(PaymentLinkStatus.PAID);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(mismatchedLink);

        var result = service.getPayment(42L, USER_ID, false, true);

        assertThat(result.orElseThrow().status()).isEqualTo("PENDING");
        verifyNoInteractions(subscriptionService);
        verify(paymentRepository, never()).findByOrderCode(42L);
    }

    @Test
    void doesNotCallPayOSWhenPaymentBelongsToAnotherUser() {
        when(paymentRepository.findByOrderCodeAndUserId(42L, USER_ID)).thenReturn(Optional.empty());

        assertThat(service.getPayment(42L, USER_ID, false, true)).isEmpty();

        verifyNoInteractions(payOS, subscriptionService);
    }

    @Test
    void createsPayOSLinkAndPersistsMatchingFifteenMinuteExpiry() {
        Tier tier = Tier.builder()
                .id(4L)
                .code("PRO")
                .name("Professional")
                .price(new BigDecimal("49000.00"))
                .durationDays(30)
                .isActive(true)
                .build();
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("49000.00"))
                .status("PENDING")
                .build();
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        CreatePaymentLinkResponse linkResponse = new CreatePaymentLinkResponse();
        linkResponse.setCheckoutUrl("https://pay.payos.vn/web/example");
        linkResponse.setQrCode("qr");
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(paymentRepository.findByUserIdAndIdempotencyKey(USER_ID, "checkout-1"))
                .thenReturn(Optional.empty());
        when(orderCodeGenerator.nextOrderCode()).thenReturn(42L);
        when(transactionWriter.createPending(
                eq(42L), eq(USER_ID), eq("checkout-1"), eq(4L), eq(new BigDecimal("49000")), any(Instant.class)))
                .thenReturn(pending);
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.create(any(CreatePaymentLinkRequest.class))).thenReturn(linkResponse);

        Instant before = Instant.now();
        var checkout = service.createCheckout(USER_ID, 4L, "checkout-1");

        ArgumentCaptor<CreatePaymentLinkRequest> requestCaptor =
                ArgumentCaptor.forClass(CreatePaymentLinkRequest.class);
        ArgumentCaptor<Instant> expiryCaptor = ArgumentCaptor.forClass(Instant.class);
        verify(requests).create(requestCaptor.capture());
        verify(transactionWriter).createPending(
                eq(42L), eq(USER_ID), eq("checkout-1"), eq(4L), eq(new BigDecimal("49000")), expiryCaptor.capture());
        Instant expiresAt = expiryCaptor.getValue();
        assertThat(Duration.between(before, expiresAt).toSeconds()).isBetween(899L, 900L);
        assertThat(requestCaptor.getValue().getExpiredAt()).isEqualTo(expiresAt.getEpochSecond());
        assertThat(checkout.getExpiresAt()).isEqualTo(expiresAt);
    }

    @Test
    void reusesOneOpenCheckoutForTheSameTierAndRemembersTheNewAttemptKey() {
        Tier tier = Tier.builder()
                .id(4L)
                .code("PRO")
                .price(new BigDecimal("49000.00"))
                .isActive(true)
                .build();
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("49000.00"))
                .checkoutUrl("https://pay.payos.vn/web/existing")
                .status("PENDING")
                .provider("PAYOS")
                .expiresAt(Instant.now().plusSeconds(300))
                .build();
        PaymentLink providerLink = new PaymentLink();
        providerLink.setOrderCode(42L);
        providerLink.setStatus(PaymentLinkStatus.PENDING);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(paymentRepository.findByUserIdAndStatusOrderByCreatedAtAsc(USER_ID, "PENDING"))
                .thenReturn(java.util.List.of(pending));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(providerLink);

        var checkout = service.createCheckout(USER_ID, 4L, "new-attempt");

        assertThat(checkout.getOrderCode()).isEqualTo(42L);
        assertThat(checkout.getCheckoutUrl()).isEqualTo("https://pay.payos.vn/web/existing");
        verify(checkoutAttemptRepository).saveAndFlush(argThat(attempt ->
                attempt.getUserId().equals(USER_ID)
                        && attempt.getIdempotencyKey().equals("new-attempt")
                        && attempt.getTransactionId().equals(8L)));
        verify(transactionWriter, never()).createPending(any(Long.class), any(), any(), any(), any(), any());
        verify(requests, never()).create(any(CreatePaymentLinkRequest.class));
    }

    @Test
    void retriesAnIdempotencyKeyAgainstItsPreviouslyMappedOrder() {
        Tier tier = Tier.builder()
                .id(4L).code("PRO").price(new BigDecimal("49000.00")).isActive(true).build();
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L).orderCode(42L).userId(USER_ID).tierId(4L)
                .amount(new BigDecimal("49000.00"))
                .checkoutUrl("https://pay.payos.vn/web/existing")
                .status("PENDING").provider("PAYOS")
                .expiresAt(Instant.now().plusSeconds(300)).build();
        PaymentLink providerLink = new PaymentLink();
        providerLink.setOrderCode(42L);
        providerLink.setStatus(PaymentLinkStatus.PENDING);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(tierRepository.findById(4L)).thenReturn(Optional.of(tier));
        when(checkoutAttemptRepository.findByUserIdAndIdempotencyKey(USER_ID, "retry-key"))
                .thenReturn(Optional.of(com.loccoc.payment.model.entity.PaymentCheckoutAttempt.builder()
                        .userId(USER_ID).idempotencyKey("retry-key").transactionId(8L).build()));
        when(paymentRepository.findById(8L)).thenReturn(Optional.of(pending));
        when(paymentRepository.findByUserIdAndStatusOrderByCreatedAtAsc(USER_ID, "PENDING"))
                .thenReturn(java.util.List.of(pending));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(providerLink);

        var checkout = service.createCheckout(USER_ID, 4L, "retry-key");

        assertThat(checkout.getOrderCode()).isEqualTo(42L);
        verify(checkoutAttemptRepository, never()).saveAndFlush(any());
        verify(requests, never()).create(any(CreatePaymentLinkRequest.class));
    }

    @Test
    void cancelsTheOpenCheckoutBeforeCreatingOneForAnotherTier() {
        Tier vipTier = Tier.builder()
                .id(5L).code("VIP").price(new BigDecimal("99000.00")).isActive(true).build();
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("49000.00"))
                .status("PENDING")
                .provider("PAYOS")
                .expiresAt(Instant.now().plusSeconds(300))
                .build();
        PaymentLink pendingLink = new PaymentLink();
        pendingLink.setOrderCode(42L);
        pendingLink.setStatus(PaymentLinkStatus.PENDING);
        PaymentLink cancelledLink = new PaymentLink();
        cancelledLink.setOrderCode(42L);
        cancelledLink.setStatus(PaymentLinkStatus.CANCELLED);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        CreatePaymentLinkResponse newLink = new CreatePaymentLinkResponse();
        newLink.setCheckoutUrl("https://pay.payos.vn/web/new");
        when(tierRepository.findById(5L)).thenReturn(Optional.of(vipTier));
        when(paymentRepository.findByUserIdAndStatusOrderByCreatedAtAsc(USER_ID, "PENDING"))
                .thenReturn(java.util.List.of(pending));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(pendingLink);
        when(requests.cancel(42L, "Replaced by a newer checkout")).thenReturn(cancelledLink);
        when(transactionWriter.transitionPendingPaymentStatus(8L, "CANCELLED")).thenReturn(1);
        when(orderCodeGenerator.nextOrderCode()).thenReturn(43L);
        when(transactionWriter.createPending(
                eq(43L), eq(USER_ID), eq("vip-attempt"), eq(5L), eq(new BigDecimal("99000")), any(Instant.class)))
                .thenReturn(PaymentTransaction.builder()
                        .id(9L).orderCode(43L).userId(USER_ID).tierId(5L)
                        .amount(new BigDecimal("99000")).status("PENDING").build());
        when(requests.create(any(CreatePaymentLinkRequest.class))).thenReturn(newLink);

        var checkout = service.createCheckout(USER_ID, 5L, "vip-attempt");

        assertThat(checkout.getOrderCode()).isEqualTo(43L);
        verify(requests).cancel(42L, "Replaced by a newer checkout");
        verify(transactionWriter).transitionPendingPaymentStatus(8L, "CANCELLED");
        verify(requests).create(any(CreatePaymentLinkRequest.class));
    }

    @Test
    void doesNotCreateAnotherCheckoutWhileTheExistingPaymentIsProcessing() {
        Tier vipTier = Tier.builder()
                .id(5L).code("VIP").price(new BigDecimal("99000.00")).isActive(true).build();
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L).orderCode(42L).userId(USER_ID).tierId(4L)
                .amount(new BigDecimal("49000.00")).status("PENDING").provider("PAYOS")
                .expiresAt(Instant.now().plusSeconds(300)).build();
        PaymentLink processingLink = new PaymentLink();
        processingLink.setOrderCode(42L);
        processingLink.setStatus(PaymentLinkStatus.PROCESSING);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(tierRepository.findById(5L)).thenReturn(Optional.of(vipTier));
        when(paymentRepository.findByUserIdAndStatusOrderByCreatedAtAsc(USER_ID, "PENDING"))
                .thenReturn(java.util.List.of(pending));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(processingLink);

        assertThatThrownBy(() -> service.createCheckout(USER_ID, 5L, "vip-attempt"))
                .isInstanceOf(com.loccoc.payment.exception.ConflictException.class)
                .hasMessageContaining("processing");

        verify(requests, never()).cancel(any(Long.class), any(String.class));
        verify(requests, never()).create(any(CreatePaymentLinkRequest.class));
        verify(transactionWriter, never()).createPending(any(Long.class), any(), any(), any(), any(), any());
    }

    @Test
    void doesNotCreateAnotherCheckoutWhenTheExistingPaymentIsAlreadyPaidAtProvider() {
        Tier vipTier = Tier.builder()
                .id(5L).code("VIP").price(new BigDecimal("99000.00")).isActive(true).build();
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L).orderCode(42L).userId(USER_ID).tierId(4L)
                .amount(new BigDecimal("49000.00")).status("PENDING").provider("PAYOS")
                .expiresAt(Instant.now().plusSeconds(300)).build();
        PaymentLink paidLink = new PaymentLink();
        paidLink.setOrderCode(42L);
        paidLink.setStatus(PaymentLinkStatus.PAID);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(tierRepository.findById(5L)).thenReturn(Optional.of(vipTier));
        when(paymentRepository.findByUserIdAndStatusOrderByCreatedAtAsc(USER_ID, "PENDING"))
                .thenReturn(java.util.List.of(pending));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(paidLink);

        assertThatThrownBy(() -> service.createCheckout(USER_ID, 5L, "vip-attempt"))
                .isInstanceOf(com.loccoc.payment.exception.ConflictException.class)
                .hasMessageContaining("completing");

        verify(requests, never()).cancel(any(Long.class), any(String.class));
        verify(requests, never()).create(any(CreatePaymentLinkRequest.class));
        verify(transactionWriter, never()).createPending(any(Long.class), any(), any(), any(), any(), any());
    }

    @Test
    void doesNotCreateANewCheckoutWhenCancellationCannotBeConfirmed() {
        Tier vipTier = Tier.builder()
                .id(5L).code("VIP").price(new BigDecimal("99000.00")).isActive(true).build();
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L).orderCode(42L).userId(USER_ID).tierId(4L)
                .amount(new BigDecimal("49000.00")).status("PENDING").provider("PAYOS")
                .expiresAt(Instant.now().plusSeconds(300)).build();
        PaymentLink pendingLink = new PaymentLink();
        pendingLink.setOrderCode(42L);
        pendingLink.setStatus(PaymentLinkStatus.PENDING);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(tierRepository.findById(5L)).thenReturn(Optional.of(vipTier));
        when(paymentRepository.findByUserIdAndStatusOrderByCreatedAtAsc(USER_ID, "PENDING"))
                .thenReturn(java.util.List.of(pending));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(pendingLink, pendingLink);
        when(requests.cancel(42L, "Replaced by a newer checkout"))
                .thenThrow(new IllegalStateException("provider unavailable"));

        assertThatThrownBy(() -> service.createCheckout(USER_ID, 5L, "vip-attempt"))
                .isInstanceOf(PaymentProviderException.class)
                .hasMessageContaining("safely replace");

        verify(requests).cancel(42L, "Replaced by a newer checkout");
        verify(requests, never()).create(any(CreatePaymentLinkRequest.class));
        verify(transactionWriter, never()).createPending(any(Long.class), any(), any(), any(), any(), any());
    }

    @Test
    void reconcilesProviderBeforeFailingAnExpiredPendingPayment() {
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("49000.00"))
                .status("PENDING")
                .provider("PAYOS")
                .expiresAt(Instant.now().minusSeconds(1))
                .build();
        PaymentLink unpaidLink = new PaymentLink();
        unpaidLink.setOrderCode(42L);
        unpaidLink.setStatus(PaymentLinkStatus.PENDING);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(paymentRepository.findByOrderCodeAndUserId(42L, USER_ID))
                .thenReturn(Optional.of(pending));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(unpaidLink);
        doAnswer(invocation -> {
            pending.setStatus("FAILED");
            return 1;
        }).when(transactionWriter).markExpired(eq(8L), any(Instant.class), any());

        var result = service.getPayment(42L, USER_ID, false, true);

        assertThat(result.orElseThrow().status()).isEqualTo("FAILED");
        verify(requests).get(42L);
        verify(transactionWriter).markExpired(eq(8L), any(Instant.class), any());
    }

    @Test
    void cancelsOnlyAfterPayOSConfirmsAndPersistsTheCancelledStatus() {
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("49000.00"))
                .status("PENDING")
                .provider("PAYOS")
                .build();
        PaymentTransaction cancelled = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("49000.00"))
                .status("CANCELLED")
                .provider("PAYOS")
                .build();
        PaymentLink pendingLink = new PaymentLink();
        pendingLink.setOrderCode(42L);
        pendingLink.setStatus(PaymentLinkStatus.PENDING);
        PaymentLink cancelledLink = new PaymentLink();
        cancelledLink.setOrderCode(42L);
        cancelledLink.setStatus(PaymentLinkStatus.CANCELLED);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(paymentRepository.findByOrderCodeAndUserId(42L, USER_ID))
                .thenReturn(Optional.of(pending), Optional.of(cancelled));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(pendingLink);
        when(requests.cancel(42L, "User requested cancellation")).thenReturn(cancelledLink);
        when(transactionWriter.transitionPendingPaymentStatus(8L, "CANCELLED")).thenReturn(1);

        var result = service.cancelPayment(42L, USER_ID);

        assertThat(result.orElseThrow().status()).isEqualTo("CANCELLED");
        verify(requests).cancel(42L, "User requested cancellation");
        verify(transactionWriter).transitionPendingPaymentStatus(8L, "CANCELLED");
    }

    @Test
    void reconcilesAlreadyPaidOrderInsteadOfCancellingIt() {
        PaymentTransaction pending = PaymentTransaction.builder()
                .id(8L)
                .orderCode(42L)
                .userId(USER_ID)
                .tierId(4L)
                .amount(new BigDecimal("49000.00"))
                .status("PENDING")
                .provider("PAYOS")
                .build();
        PaymentLink paidLink = new PaymentLink();
        paidLink.setOrderCode(42L);
        paidLink.setAmount(49000L);
        paidLink.setAmountPaid(49000L);
        paidLink.setStatus(PaymentLinkStatus.PAID);
        PaymentRequestsService requests = mock(PaymentRequestsService.class);
        when(paymentRepository.findByOrderCodeAndUserId(42L, USER_ID))
                .thenReturn(Optional.of(pending));
        when(payOS.paymentRequests()).thenReturn(requests);
        when(requests.get(42L)).thenReturn(paidLink);
        doAnswer(invocation -> {
            pending.setStatus("SUCCESS");
            return null;
        }).when(subscriptionService).processPaymentWebhook(42L, 49000L, null, "SUCCESS");

        var result = service.cancelPayment(42L, USER_ID);

        assertThat(result.orElseThrow().status()).isEqualTo("SUCCESS");
        verify(requests, never()).cancel(any(Long.class), any(String.class));
        verify(subscriptionService).processPaymentWebhook(42L, 49000L, null, "SUCCESS");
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
        when(transactionWriter.createPending(
                eq(42L), eq(USER_ID), eq("checkout-1"), eq(4L), eq(new BigDecimal("1000")), any(Instant.class)))
                .thenReturn(pending);
        when(payOS.paymentRequests()).thenThrow(new IllegalStateException("provider unavailable"));

        assertThatThrownBy(() -> service.createCheckout(USER_ID, 4L, "checkout-1"))
                .isInstanceOf(PaymentProviderException.class)
                .hasMessage("Failed to initiate payment with PayOS");

        verify(transactionWriter).markFailed(8L);
    }
}
