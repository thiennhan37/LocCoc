package com.loccoc.payment.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import com.loccoc.payment.repository.TierRepository;
import com.loccoc.payment.repository.UserSubscriptionRepository;
import java.math.BigDecimal;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class SubscriptionServiceTest {
    private static final String OWNER = "4da90304-246e-4c82-98a8-47b3c49e15c2";
    private final TierRepository tiers = mock(TierRepository.class);
    private final PaymentTransactionRepository payments = mock(PaymentTransactionRepository.class);
    private final UserSubscriptionRepository subscriptions = mock(UserSubscriptionRepository.class);
    private final BillingAccountLock lock = mock(BillingAccountLock.class);
    private final SubscriptionService service = new SubscriptionService(
            subscriptions, tiers, payments, lock, null, null, new ObjectMapper());

    @Test
    void listsLegacyProAsGoldUsingPaymentCatalogPrices() {
        when(tiers.findByIsActiveTrueAndCodeIn(anyList())).thenReturn(List.of(tier(3L, "VIP"), tier(2L, "PRO")));

        assertThat(service.availablePlans()).extracting(SubscriptionService.Plan::code).containsExactly("GOLD", "VIP");
        assertThat(service.availablePlans().get(0).price()).isEqualTo(1000);
    }

    @Test
    void validatesAmountAndLinkAndOnlyAppliesAConfirmedOrderOnce() {
        var order = PaymentTransaction.builder().userId(OWNER).amount(BigDecimal.valueOf(1000))
                .orderCode(42L).tierId(2L).paymentLinkId("test-link-1234").durationDays(30).status("PENDING").build();
        when(payments.findOwner(42L)).thenReturn(Optional.of(OWNER));
        when(payments.lockOrder(42L)).thenReturn(Optional.of(order));
        when(tiers.findById(2L)).thenReturn(Optional.of(tier(2L, "PRO")));

        TransactionSynchronizationManager.initSynchronization();
        try {
            service.processSuccessfulPayment(42L, 999L, "test-link-1234", "reference");
            service.processSuccessfulPayment(42L, 1000L, "wrong-link-1234", "reference");
            verifyNoInteractions(subscriptions);
            assertThat(order.getStatus()).isEqualTo("PENDING");

            service.processSuccessfulPayment(42L, 1000L, "test-link-1234", "reference");
            service.processSuccessfulPayment(42L, 1000L, "test-link-1234", "reference");

            verify(subscriptions, times(1)).save(argThat((UserSubscription sub) ->
                    OWNER.equals(sub.getUserId()) && sub.getEndDate().equals(sub.getStartDate().plusDays(30))));
            assertThat(order.getStatus()).isEqualTo("SUCCESS");
            assertThat(TransactionSynchronizationManager.getSynchronizations()).hasSize(1);
        } finally {
            TransactionSynchronizationManager.clearSynchronization();
        }
    }

    private Tier tier(long id, String code) {
        return Tier.builder().id(id).code(code).price(BigDecimal.valueOf(1000))
                .durationDays(30).isActive(true).build();
    }
}
