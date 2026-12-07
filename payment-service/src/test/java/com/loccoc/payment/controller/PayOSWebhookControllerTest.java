package com.loccoc.payment.controller;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.exception.GlobalExceptionHandler;
import com.loccoc.payment.service.SubscriptionService;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import vn.payos.PayOS;
import vn.payos.exception.WebhookException;
import vn.payos.model.webhooks.ConfirmWebhookResponse;
import vn.payos.model.webhooks.WebhookData;
import vn.payos.service.blocking.webhooks.WebhooksService;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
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
        PayOSWebhookController controller =
                new PayOSWebhookController(payOS, mock(SubscriptionService.class), new ObjectMapper());

        var response = controller.confirmWebhookUrl(
                Map.of("webhookUrl", "https://example.test/webhook"),
                "22222222-2222-4222-8222-222222222222",
                "user",
                "user"
        );

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.FORBIDDEN);
        verifyNoInteractions(payOS);
    }

    @Test
    void allowsAdminRoleFromPluralRolesHeaderToConfirmWebhookUrl() {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        when(webhooks.confirm("https://example.test/webhook"))
                .thenReturn(new ConfirmWebhookResponse());
        PayOSWebhookController controller =
                new PayOSWebhookController(payOS, mock(SubscriptionService.class), new ObjectMapper());

        var response = controller.confirmWebhookUrl(
                Map.of("webhookUrl", "https://example.test/webhook"),
                "22222222-2222-4222-8222-222222222222",
                null,
                "user,ROLE_ADMIN"
        );

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.OK);
        verify(webhooks).confirm("https://example.test/webhook");
    }

    @Test
    void returnsBadRequestWhenPayOSSignatureVerificationFails() throws Exception {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        when(webhooks.verify(any())).thenThrow(new WebhookException("invalid signature"));
        SubscriptionService subscriptionService = mock(SubscriptionService.class);
        MockMvc mockMvc = createMockMvc(payOS, subscriptionService);

        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isBadRequest());

        verifyNoInteractions(subscriptionService);
    }

    @Test
    void propagatesUnexpectedVerificationFailureAsInternalServerError() throws Exception {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        when(webhooks.verify(any())).thenThrow(new IllegalStateException("verification service unavailable"));
        MockMvc mockMvc = createMockMvc(payOS, mock(SubscriptionService.class));

        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isInternalServerError());
    }

    @Test
    void returnsInternalServerErrorWhenDatabaseProcessingFails() throws Exception {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        WebhookData verifiedData = new WebhookData();
        verifiedData.setOrderCode(123L);
        verifiedData.setAmount(1999L);
        verifiedData.setReference("bank-ref");
        verifiedData.setCode("00");
        verifiedData.setDesc("success");
        when(webhooks.verify(any())).thenReturn(verifiedData);
        SubscriptionService subscriptionService = mock(SubscriptionService.class);
        doThrow(new DataAccessResourceFailureException("database unavailable"))
                .when(subscriptionService).processPaymentWebhook(123L, 1999L, "bank-ref", "SUCCESS");
        MockMvc mockMvc = createMockMvc(payOS, subscriptionService);

        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isInternalServerError());
    }

    @Test
    void returnsBadRequestWhenVerifiedAmountDoesNotMatchTheRecordedOrder() throws Exception {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        WebhookData verifiedData = verifiedData("00", "success");
        verifiedData.setAmount(1998L);
        when(webhooks.verify(any())).thenReturn(verifiedData);
        SubscriptionService subscriptionService = mock(SubscriptionService.class);
        doThrow(new IllegalArgumentException("Payment amount does not match the recorded order"))
                .when(subscriptionService).processPaymentWebhook(123L, 1998L, "bank-ref", "SUCCESS");
        MockMvc mockMvc = createMockMvc(payOS, subscriptionService);

        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isBadRequest());
    }

    @Test
    void mapsVerifiedPaymentFailureAndCancellationToTerminalStatuses() throws Exception {
        PayOS payOS = mock(PayOS.class);
        WebhooksService webhooks = mock(WebhooksService.class);
        when(payOS.webhooks()).thenReturn(webhooks);
        when(webhooks.verify(any())).thenReturn(
                verifiedData("01", "Payment failed"),
                verifiedData("01", "Payment cancelled")
        );
        SubscriptionService subscriptionService = mock(SubscriptionService.class);
        MockMvc mockMvc = createMockMvc(payOS, subscriptionService);

        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isOk());
        mockMvc.perform(post("/payments/webhook/payos")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(VALID_PAYLOAD))
                .andExpect(status().isOk());

        verify(subscriptionService).processPaymentWebhook(123L, 1999L, "bank-ref", "FAILED");
        verify(subscriptionService).processPaymentWebhook(123L, 1999L, "bank-ref", "CANCELLED");
    }

    private WebhookData verifiedData(String code, String description) {
        WebhookData data = new WebhookData();
        data.setOrderCode(123L);
        data.setAmount(1999L);
        data.setReference("bank-ref");
        data.setCode(code);
        data.setDesc(description);
        return data;
    }

    private MockMvc createMockMvc(PayOS payOS, SubscriptionService subscriptionService) {
        PayOSWebhookController controller =
                new PayOSWebhookController(payOS, subscriptionService, new ObjectMapper());
        return MockMvcBuilders.standaloneSetup(controller)
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }
}
