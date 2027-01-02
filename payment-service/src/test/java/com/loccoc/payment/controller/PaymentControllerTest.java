package com.loccoc.payment.controller;

import com.loccoc.payment.model.dto.PaymentTransactionResponse;
import com.loccoc.payment.service.BillingIdentity;
import com.loccoc.payment.service.PayOSPaymentService;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;

import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.*;

class PaymentControllerTest {

    private static final String USER_ID = "11111111-1111-4111-8111-111111111111";

    @Test
    void scopesPaymentLookupToUserAndReturnsNotFoundForOtherUsers() {
        PayOSPaymentService service = mock(PayOSPaymentService.class);
        PaymentController controller = new PaymentController(service, mock(BillingIdentity.class));
        when(service.getPayment(42L, USER_ID, false, false)).thenReturn(Optional.empty());

        var response = controller.getPayment(42L, USER_ID, "user", null, false);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.NOT_FOUND);
        verify(service).getPayment(42L, USER_ID, false, false);
    }

    @Test
    void grantsAdminHistoryScopeAndAppliesPaginationBounds() {
        PayOSPaymentService service = mock(PayOSPaymentService.class);
        PaymentController controller = new PaymentController(service, mock(BillingIdentity.class));
        var pageRequest = PageRequest.of(1, 25, Sort.by(Sort.Direction.DESC, "createdAt"));
        when(service.getPaymentHistory(USER_ID, true, pageRequest))
                .thenReturn(new PageImpl<>(List.of(), pageRequest, 0));

        var response = controller.getPaymentHistory(USER_ID, "ROLE_ADMIN", null, 1, 25);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.OK);
        verify(service).getPaymentHistory(USER_ID, true, pageRequest);
        assertThatThrownBy(() -> controller.getPaymentHistory(USER_ID, "user", null, 0, 101))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void acceptsAdminRoleFromPluralRolesHeaderForPaymentLookup() {
        PayOSPaymentService service = mock(PayOSPaymentService.class);
        PaymentController controller = new PaymentController(service, mock(BillingIdentity.class));
        when(service.getPayment(42L, USER_ID, true, true)).thenReturn(Optional.empty());

        var response = controller.getPayment(42L, USER_ID, null, "user,ROLE_ADMIN", true);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.NOT_FOUND);
        verify(service).getPayment(42L, USER_ID, true, true);
    }

    @Test
    void scopesPaymentCancellationToAuthenticatedUser() {
        PayOSPaymentService service = mock(PayOSPaymentService.class);
        PaymentController controller = new PaymentController(service, mock(BillingIdentity.class));
        when(service.cancelPayment(42L, USER_ID)).thenReturn(Optional.empty());

        var response = controller.cancelPayment(42L, USER_ID);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.NOT_FOUND);
        verify(service).cancelPayment(42L, USER_ID);
    }
}
