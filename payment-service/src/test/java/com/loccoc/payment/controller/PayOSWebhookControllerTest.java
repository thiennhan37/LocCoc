package com.loccoc.payment.controller;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.config.PayOSConfig;
import com.loccoc.payment.exception.GlobalExceptionHandler;
import com.loccoc.payment.service.BillingIdentity;
import com.loccoc.payment.service.SubscriptionService;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.server.ResponseStatusException;
import vn.payos.PayOS;
import vn.payos.exception.WebhookException;
import vn.payos.model.webhooks.ConfirmWebhookResponse;
import vn.payos.model.webhooks.Webhook;
import vn.payos.model.webhooks.WebhookData;
import vn.payos.service.blocking.webhooks.WebhooksService;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class PayOSWebhookControllerTest {

    private static final String VALID_PAYLOAD = """
            {
              "code": "00",
              "desc": "success",
              "success": true,
              "data": {"orderCode": 123, "amount": 1999, "code": "00", "reference": "bank-ref"},
              "signature": "signed"
            }
            """;

    @Test
    void rejectsWebhookConfirmationWithoutAdminRoleBeforeCallingPayOS() {
        PayOS payOS = mock(PayOS.class);
        BillingIdentity identity = mock(BillingIdentity.class);
        when(identity.requireAccount("Bearer user")).thenReturn(
                new BillingIdentity.Account("22222222-2222-4222-8222-222222222222", "user"));
        PayOSWebhookController controller = controller(
                payOS, mock(PayOSConfig.class), mock(SubscriptionService.class), identity);

        assertThatThrownBy(() -> controller.confirmWebhookUrl(
                "Bearer user",
                Map.of("webhookUrl", "https://example.test/webhook")))
                .isInstanceOf(ResponseStatusException.class)
                .extracting(error -> ((ResponseStatusException) error).getStatusCode())
                .isEqualTo(HttpStatus.FORBIDDEN);
        verifyNoInteractions(payOS);
    }

    @Test
    void allowsVerifiedAdminToConfirmWebhookUrl() {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        when(webhooks.confirm("https://example.test/webhook")).thenReturn(new ConfirmWebhookResponse());
        PayOSConfig configuration = mock(PayOSConfig.class);
        when(configuration.isConfigured()).thenReturn(true);
        BillingIdentity identity = mock(BillingIdentity.class);
        when(identity.requireAccount("Bearer admin")).thenReturn(
                new BillingIdentity.Account("22222222-2222-4222-8222-222222222222", "ADMIN"));
        PayOSWebhookController controller = controller(
                payOS, configuration, mock(SubscriptionService.class), identity);

        var response = controller.confirmWebhookUrl(
                "Bearer admin",
                Map.of("webhookUrl", "https://example.test/webhook"));

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.OK);
        verify(webhooks).confirm("https://example.test/webhook");
    }

    @Test
    void returnsBadRequestWhenPayOSSignatureVerificationFails() throws Exception {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        when(webhooks.verify(any(Webhook.class))).thenThrow(new WebhookException("invalid signature"));
        SubscriptionService subscriptions = mock(SubscriptionService.class);
        MockMvc mockMvc = createMockMvc(payOS, subscriptions);

        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isBadRequest());

        verifyNoInteractions(subscriptions);
    }

    @Test
    void propagatesUnexpectedVerificationFailureAsInternalServerError() throws Exception {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        when(webhooks.verify(any(Webhook.class))).thenThrow(new IllegalStateException("verification unavailable"));
        MockMvc mockMvc = createMockMvc(payOS, mock(SubscriptionService.class));

        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isInternalServerError());
    }

    @Test
    void returnsServiceUnavailableWhenPayOSIsNotConfigured() throws Exception {
        PayOS payOS = mock(PayOS.class);
        PayOSConfig configuration = mock(PayOSConfig.class);
        when(configuration.isConfigured()).thenReturn(false);
        MockMvc mockMvc = createMockMvc(payOS, mock(SubscriptionService.class), configuration);

        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isServiceUnavailable());

        verifyNoInteractions(payOS);
    }

    @Test
    void processesVerifiedFailureAndCancellationStatuses() throws Exception {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        when(webhooks.verify(any(Webhook.class))).thenReturn(
                verifiedData("01", "Payment failed"),
                verifiedData("01", "Payment cancelled"));
        SubscriptionService subscriptions = mock(SubscriptionService.class);
        MockMvc mockMvc = createMockMvc(payOS, subscriptions);

        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isOk());
        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isOk());

        verify(subscriptions).processPaymentWebhook(123L, 1999L, "bank-ref", "FAILED");
        verify(subscriptions).processPaymentWebhook(123L, 1999L, "bank-ref", "CANCELLED");
    }

    @Test
    void rejectsVerifiedWebhookWithUnsupportedCurrency() throws Exception {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        WebhookData data = verifiedData("00", "success");
        data.setCurrency("USD");
        when(webhooks.verify(any(Webhook.class))).thenReturn(data);
        SubscriptionService subscriptions = mock(SubscriptionService.class);

        createMockMvc(payOS, subscriptions).perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isBadRequest());

        verifyNoInteractions(subscriptions);
    }

    @Test
    void letsDatabaseFailuresPropagateForPayOSRetry() throws Exception {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        when(webhooks.verify(any(Webhook.class))).thenReturn(verifiedData("00", "success"));
        SubscriptionService subscriptions = mock(SubscriptionService.class);
        doThrow(new DataAccessResourceFailureException("database unavailable"))
                .when(subscriptions).processPaymentWebhook(123L, 1999L, "bank-ref", "SUCCESS");

        createMockMvc(payOS, subscriptions).perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isInternalServerError());
    }

    private WebhookData verifiedData(String code, String description) {
        WebhookData data = new WebhookData();
        data.setOrderCode(123L);
        data.setAmount(1999L);
        data.setReference("bank-ref");
        data.setCode(code);
        data.setDesc(description);
        data.setCurrency("VND");
        return data;
    }

    private PayOSWebhookController controller(
            PayOS payOS,
            PayOSConfig configuration,
            SubscriptionService subscriptions,
            BillingIdentity identity) {
        return new PayOSWebhookController(payOS, configuration, subscriptions, identity, new ObjectMapper());
    }

    private MockMvc createMockMvc(PayOS payOS, SubscriptionService subscriptions) {
        PayOSConfig configuration = mock(PayOSConfig.class);
        when(configuration.isConfigured()).thenReturn(true);
        return createMockMvc(payOS, subscriptions, configuration);
    }

    private MockMvc createMockMvc(
            PayOS payOS,
            SubscriptionService subscriptions,
            PayOSConfig configuration) {
        return MockMvcBuilders.standaloneSetup(controller(
                        payOS, configuration, subscriptions, mock(BillingIdentity.class)))
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }
}
