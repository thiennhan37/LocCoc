package com.loccoc.payment.security;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;

@Component
public class PaymentGatewayInterceptor implements HandlerInterceptor {
    private final String configuredSecret;

    public PaymentGatewayInterceptor(@Value("${payment.security.internal-gateway-secret:}") String configuredSecret) {
        this.configuredSecret = configuredSecret;
    }

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        if (configuredSecret == null || configuredSecret.isBlank()) return true;
        String provided = request.getHeader("x-internal-gateway-secret");
        if (provided == null || !MessageDigest.isEqual(
                configuredSecret.getBytes(StandardCharsets.UTF_8), provided.getBytes(StandardCharsets.UTF_8))) {
            response.setStatus(HttpServletResponse.SC_UNAUTHORIZED);
            return false;
        }
        return true;
    }
}
