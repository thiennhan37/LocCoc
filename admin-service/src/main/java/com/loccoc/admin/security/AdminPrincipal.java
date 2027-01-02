package com.loccoc.admin.security;

/**
 * Authenticated admin context resolved from trusted gateway headers.
 */
public record AdminPrincipal(
        String adminId,
        String role,
        String clientIp
) {
}
