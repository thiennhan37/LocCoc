package com.loccoc.payment.controller;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.payment.service.SubscriptionService;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import vn.payos.PayOS;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

class PayOSWebhookControllerTest {

    @Test
    void rejectsWebhookConfirmationWithoutAdminRoleBeforeCallingPayOS() {
        PayOS payOS = mock(PayOS.class);
        PayOSWebhookController controller =
                new PayOSWebhookController(payOS, mock(SubscriptionService.class), new ObjectMapper());

        var response = controller.confirmWebhookUrl(
                Map.of("webhookUrl", "https://example.test/webhook"),
                "22222222-2222-4222-8222-222222222222",
                "user"
        );

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.FORBIDDEN);
        verifyNoInteractions(payOS);
    }
}
