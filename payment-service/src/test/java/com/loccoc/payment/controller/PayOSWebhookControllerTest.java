package com.loccoc.payment.controller;

import com.loccoc.payment.config.PayOSConfig;
import com.loccoc.payment.service.BillingIdentity;
import com.loccoc.payment.service.SubscriptionService;
import org.junit.jupiter.api.Test;
import vn.payos.PayOS;
import vn.payos.model.webhooks.Webhook;
import vn.payos.model.webhooks.WebhookData;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

class PayOSWebhookControllerTest {
    private final PayOS payOS = mock(PayOS.class, RETURNS_DEEP_STUBS);
    private final SubscriptionService subscriptions = mock(SubscriptionService.class);
    private final PayOSConfig configuration = mock(PayOSConfig.class);
    private final PayOSWebhookController controller = new PayOSWebhookController(
            payOS, configuration, subscriptions, mock(BillingIdentity.class));

    @Test
    void rejectsUnverifiedWebhookWithoutChangingSubscription() {
        when(configuration.isConfigured()).thenReturn(true);
        when(payOS.webhooks().verify(any(Webhook.class))).thenThrow(new IllegalArgumentException("invalid signature"));

        assertThat(controller.handlePayOSWebhook(new Webhook()).getStatusCode().value()).isEqualTo(400);
        verifyNoInteractions(subscriptions);
    }

    @Test
    void forwardsOnlyVerifiedSuccessfulPaymentData() {
        when(configuration.isConfigured()).thenReturn(true);
        var data = mock(WebhookData.class);
        when(data.getCode()).thenReturn("00");
        when(data.getCurrency()).thenReturn("VND");
        when(data.getOrderCode()).thenReturn(42L);
        when(data.getAmount()).thenReturn(1000L);
        when(data.getPaymentLinkId()).thenReturn("test-link-1234");
        when(data.getReference()).thenReturn("reference");
        when(payOS.webhooks().verify(any(Webhook.class))).thenReturn(data);

        assertThat(controller.handlePayOSWebhook(new Webhook()).getStatusCode().value()).isEqualTo(200);
        verify(subscriptions).processSuccessfulPayment(42L, 1000L, "test-link-1234", "reference");
    }
}
