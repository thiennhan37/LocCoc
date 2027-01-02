package com.loccoc.admin.security;

import com.loccoc.admin.exception.ForbiddenException;
import com.loccoc.admin.exception.UnauthorizedException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;

import java.net.InetAddress;
import java.net.UnknownHostException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.Locale;
import java.util.Set;
import java.util.UUID;

/**
 * Enforces UUID identity and Admin RBAC on all /admin/** endpoints.
 */
@Component
@RequiredArgsConstructor
public class AdminAuthInterceptor implements HandlerInterceptor {

    public static final String PRINCIPAL_ATTR = "loccoc.admin.principal";
    private static final Set<String> ALLOWED_ROLES = Set.of("admin", "role_admin", "super_admin");

    private final AdminSecurityProperties securityProperties;

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        verifyInternalSecretIfConfigured(request);

        String rawUserId = request.getHeader("x-user-id");
        if (rawUserId == null || rawUserId.isBlank()) {
            throw new UnauthorizedException("Missing authenticated user identity");
        }
        String adminId;
        try {
            String candidate = rawUserId.trim();
            UUID uuid = UUID.fromString(candidate);
            if (!uuid.toString().equalsIgnoreCase(candidate)) {
                throw new IllegalArgumentException("UUID must use canonical format");
            }
            adminId = uuid.toString();
        } catch (IllegalArgumentException ex) {
            throw new UnauthorizedException("Invalid authenticated user ID format");
        }

        String matchedRole = resolveAllowedAdminRole(
                request.getHeader("x-user-role"),
                request.getHeader("x-user-roles")
        );
        if (matchedRole == null) {
            throw new ForbiddenException("Admin role is required");
        }

        String clientIp = extractClientIp(request);
        request.setAttribute(PRINCIPAL_ATTR, new AdminPrincipal(adminId, matchedRole, clientIp));
        return true;
    }

    private void verifyInternalSecretIfConfigured(HttpServletRequest request) {
        String configuredSecret = securityProperties.getInternalGatewaySecret();
        if (configuredSecret == null || configuredSecret.isBlank()) {
            return;
        }
        String providedSecret = request.getHeader("x-internal-gateway-secret");
        if (providedSecret == null || !MessageDigest.isEqual(
                configuredSecret.getBytes(StandardCharsets.UTF_8),
                providedSecret.getBytes(StandardCharsets.UTF_8))) {
            throw new UnauthorizedException("Invalid internal gateway credential");
        }
    }

    private String resolveAllowedAdminRole(String singleRoleHeader, String multiRolesHeader) {
        String combined = String.join(",",
                singleRoleHeader != null ? singleRoleHeader : "",
                multiRolesHeader != null ? multiRolesHeader : "");
        return Arrays.stream(combined.split(","))
                .map(String::trim)
                .map(role -> role.toLowerCase(Locale.ROOT))
                .filter(ALLOWED_ROLES::contains)
                .findFirst()
                .orElse(null);
    }

    private String extractClientIp(HttpServletRequest request) {
        String realIp = request.getHeader("x-real-ip");
        if (isValidIpAddress(realIp)) {
            return realIp.trim();
        }
        String forwardedFor = request.getHeader("x-forwarded-for");
        if (forwardedFor != null && !forwardedFor.isBlank()) {
            int commaIdx = forwardedFor.indexOf(',');
            String first = commaIdx >= 0 ? forwardedFor.substring(0, commaIdx) : forwardedFor;
            if (isValidIpAddress(first)) {
                return first.trim();
            }
        }
        return request.getRemoteAddr();
    }

    private boolean isValidIpAddress(String value) {
        if (value == null || value.isBlank()) {
            return false;
        }
        String candidate = value.trim();
        if (candidate.indexOf(':') >= 0) {
            try {
                InetAddress.getByName(candidate);
                return true;
            } catch (UnknownHostException ex) {
                return false;
            }
        }
        String[] octets = candidate.split("\\.", -1);
        if (octets.length != 4) {
            return false;
        }
        for (String octet : octets) {
            if (octet.isEmpty() || octet.length() > 3
                    || !octet.chars().allMatch(character -> character >= '0' && character <= '9')) {
                return false;
            }
            int valueNumber = Integer.parseInt(octet);
            if (valueNumber > 255) {
                return false;
            }
        }
        return true;
    }
}
