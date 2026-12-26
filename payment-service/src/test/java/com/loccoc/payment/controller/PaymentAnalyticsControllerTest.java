package com.loccoc.payment.controller;

import com.loccoc.payment.model.dto.PaymentAnalyticsResponse;
import com.loccoc.payment.service.PaymentAnalyticsService;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import java.math.BigDecimal;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class PaymentAnalyticsControllerTest {

    private static final String ADMIN_ID = "11111111-1111-4111-8111-111111111111";

    @Test
    void allowsAnAdminToReadPaymentAnalytics() {
        PaymentAnalyticsService service = mock(PaymentAnalyticsService.class);
        PaymentAnalyticsController controller = new PaymentAnalyticsController(service);
        PaymentAnalyticsResponse analytics = new PaymentAnalyticsResponse(
                2, 1, 0, 1, new BigDecimal("89000.00"), new BigDecimal("50.00"), List.of());
        when(service.getDashboardAnalytics(30)).thenReturn(analytics);

        var response = controller.getDashboardAnalytics(ADMIN_ID, "ROLE_ADMIN", null, 30);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(response.getBody().getData()).isEqualTo(analytics);
        verify(service).getDashboardAnalytics(30);
    }

    @Test
    void rejectsNonAdminAndInvalidUserHeaders() {
        PaymentAnalyticsController controller =
                new PaymentAnalyticsController(mock(PaymentAnalyticsService.class));

        assertThatThrownBy(() -> controller.getDashboardAnalytics(ADMIN_ID, "USER", null, 30))
                .isInstanceOf(ResponseStatusException.class)
                .extracting(error -> ((ResponseStatusException) error).getStatusCode())
                .isEqualTo(HttpStatus.FORBIDDEN);
        assertThatThrownBy(() -> controller.getDashboardAnalytics("not-a-uuid", "ADMIN", null, 30))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
