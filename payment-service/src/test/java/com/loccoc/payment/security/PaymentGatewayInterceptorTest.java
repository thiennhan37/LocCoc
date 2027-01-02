package com.loccoc.payment.security;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import static org.assertj.core.api.Assertions.assertThat;

class PaymentGatewayInterceptorTest {
    private static final String SECRET = "a-random-internal-secret-with-32-chars";

    @Test
    void rejectsRequestsWithoutTheConfiguredGatewayCredential() {
        PaymentGatewayInterceptor interceptor = new PaymentGatewayInterceptor(SECRET);
        MockHttpServletResponse response = new MockHttpServletResponse();

        boolean allowed = interceptor.preHandle(new MockHttpServletRequest(), response, new Object());

        assertThat(allowed).isFalse();
        assertThat(response.getStatus()).isEqualTo(401);
    }

    @Test
    void allowsRequestsWithMatchingGatewayCredential() {
        PaymentGatewayInterceptor interceptor = new PaymentGatewayInterceptor(SECRET);
        MockHttpServletRequest request = new MockHttpServletRequest();
        request.addHeader("x-internal-gateway-secret", SECRET);

        assertThat(interceptor.preHandle(request, new MockHttpServletResponse(), new Object())).isTrue();
    }
}
