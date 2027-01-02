package com.loccoc.payment.security;

import java.util.Arrays;
import java.util.Locale;
import java.util.UUID;

public final class PaymentSecurity {

    private PaymentSecurity() {
    }

    public static String requireCanonicalUserId(String rawUserId) {
        if (rawUserId == null || rawUserId.isBlank()) {
            throw new IllegalArgumentException("x-user-id must be a UUID");
        }
        String candidate = rawUserId.trim();
        try {
            UUID uuid = UUID.fromString(candidate);
            if (!uuid.toString().equalsIgnoreCase(candidate)) {
                throw new IllegalArgumentException("x-user-id must be a canonical UUID");
            }
            return uuid.toString();
        } catch (IllegalArgumentException ex) {
            throw new IllegalArgumentException("x-user-id must be a UUID", ex);
        }
    }

    public static boolean hasAdminRole(String... roleHeaders) {
        if (roleHeaders == null || roleHeaders.length == 0) {
            return false;
        }
        return Arrays.stream(roleHeaders)
                .filter(roles -> roles != null && !roles.isBlank())
                .flatMap(roles -> Arrays.stream(roles.split(",")))
                .map(String::trim)
                .map(role -> role.toLowerCase(Locale.ROOT))
                .anyMatch(role -> role.equals("admin")
                        || role.equals("role_admin")
                        || role.equals("super_admin"));
    }
}
