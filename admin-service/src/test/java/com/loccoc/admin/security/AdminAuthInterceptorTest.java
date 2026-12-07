package com.loccoc.admin.security;

import com.loccoc.admin.exception.ForbiddenException;
import com.loccoc.admin.exception.GlobalExceptionHandler;
import com.loccoc.admin.exception.UnauthorizedException;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class AdminAuthInterceptorTest {

    private static final String VALID_USER_ID = "2d7a364e-3c33-4a46-9551-e4d6fbb6c69a";

    @Test
    void storesNormalizedPrincipalFromTrustedHeaders() throws Exception {
        AdminAuthInterceptor interceptor = new AdminAuthInterceptor(new AdminSecurityProperties());
        MockHttpServletRequest request = requestWithIdentity();
        request.addHeader("x-user-id", VALID_USER_ID.toUpperCase());
        request.addHeader("x-user-roles", "user, ROLE_ADMIN");
        request.addHeader("x-real-ip", " 203.0.113.7 ");
        request.addHeader("x-forwarded-for", "198.51.100.8, 198.51.100.9");

        assertThat(interceptor.preHandle(request, new MockHttpServletResponse(), new Object())).isTrue();
        assertThat(request.getAttribute(AdminAuthInterceptor.PRINCIPAL_ATTR))
                .isEqualTo(new AdminPrincipal(VALID_USER_ID, "role_admin", "203.0.113.7"));
    }

    @Test
    void rejectsMissingOrNonCanonicalUserId() {
        AdminAuthInterceptor interceptor = new AdminAuthInterceptor(new AdminSecurityProperties());
        MockHttpServletRequest missingId = new MockHttpServletRequest();

        assertThatThrownBy(() -> interceptor.preHandle(
                missingId, new MockHttpServletResponse(), new Object()))
                .isInstanceOf(UnauthorizedException.class)
                .satisfies(exception -> assertThat(new GlobalExceptionHandler()
                        .handleUnauthorized((UnauthorizedException) exception)
                        .getStatusCode()).isEqualTo(HttpStatus.UNAUTHORIZED));

        MockHttpServletRequest malformedId = requestWithIdentity();
        malformedId.addHeader("x-user-id", "1-1-1-1-1");
        assertThatThrownBy(() -> interceptor.preHandle(
                malformedId, new MockHttpServletResponse(), new Object()))
                .isInstanceOf(UnauthorizedException.class);
    }

    @Test
    void rejectsRequestsWithoutAnAllowedAdminRole() {
        AdminAuthInterceptor interceptor = new AdminAuthInterceptor(new AdminSecurityProperties());
        MockHttpServletRequest request = requestWithIdentity();
        request.addHeader("x-user-id", VALID_USER_ID);
        request.addHeader("x-user-role", "moderator");

        assertThatThrownBy(() -> interceptor.preHandle(
                request, new MockHttpServletResponse(), new Object()))
                .isInstanceOf(ForbiddenException.class)
                .satisfies(exception -> assertThat(new GlobalExceptionHandler()
                        .handleForbidden((ForbiddenException) exception)
                        .getStatusCode()).isEqualTo(HttpStatus.FORBIDDEN));
    }

    @Test
    void enforcesConfiguredGatewaySecretEvenForOptionsRequests() {
        AdminSecurityProperties properties = new AdminSecurityProperties();
        properties.setInternalGatewaySecret("shared-secret");
        AdminAuthInterceptor interceptor = new AdminAuthInterceptor(properties);
        MockHttpServletRequest request = new MockHttpServletRequest("OPTIONS", "/admin/tiers");
        request.addHeader("x-user-id", VALID_USER_ID);
        request.addHeader("x-user-role", "admin");

        assertThatThrownBy(() -> interceptor.preHandle(
                request, new MockHttpServletResponse(), new Object()))
                .isInstanceOf(UnauthorizedException.class);

        request.addHeader("x-internal-gateway-secret", "shared-secret");
        assertThat(interceptor.preHandle(request, new MockHttpServletResponse(), new Object())).isTrue();
    }

    @Test
    void doesNotBypassAuthenticationForOptionsRequestsWhenSecretIsDisabled() {
        AdminAuthInterceptor interceptor = new AdminAuthInterceptor(new AdminSecurityProperties());
        MockHttpServletRequest request = new MockHttpServletRequest("OPTIONS", "/admin/tiers");

        assertThatThrownBy(() -> interceptor.preHandle(
                request, new MockHttpServletResponse(), new Object()))
                .isInstanceOf(UnauthorizedException.class);
    }

    @Test
    void resolvesClientIpFromForwardedChainWhenRealIpIsAbsent() throws Exception {
        AdminAuthInterceptor interceptor = new AdminAuthInterceptor(new AdminSecurityProperties());
        MockHttpServletRequest request = requestWithIdentity();
        request.addHeader("x-user-id", VALID_USER_ID);
        request.addHeader("x-user-role", "admin");
        request.addHeader("x-forwarded-for", "198.51.100.8, 198.51.100.9");
        request.setRemoteAddr("127.0.0.1");

        assertThat(interceptor.preHandle(request, new MockHttpServletResponse(), new Object())).isTrue();
        assertThat(((AdminPrincipal) request.getAttribute(AdminAuthInterceptor.PRINCIPAL_ATTR)).clientIp())
                .isEqualTo("198.51.100.8");
    }

    @Test
    void ignoresInvalidForwardedIpHeadersAndUsesRemoteAddress() throws Exception {
        AdminAuthInterceptor interceptor = new AdminAuthInterceptor(new AdminSecurityProperties());
        MockHttpServletRequest request = requestWithIdentity();
        request.addHeader("x-user-id", VALID_USER_ID);
        request.addHeader("x-user-role", "admin");
        request.addHeader("x-real-ip", "not-an-ip");
        request.addHeader("x-forwarded-for", "999.1.1.1, 198.51.100.9");
        request.setRemoteAddr("127.0.0.1");

        assertThat(interceptor.preHandle(request, new MockHttpServletResponse(), new Object())).isTrue();
        assertThat(((AdminPrincipal) request.getAttribute(AdminAuthInterceptor.PRINCIPAL_ATTR)).clientIp())
                .isEqualTo("127.0.0.1");
    }

    private MockHttpServletRequest requestWithIdentity() {
        return new MockHttpServletRequest("GET", "/admin/tiers");
    }
}
