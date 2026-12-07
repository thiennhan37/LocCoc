package com.loccoc.payment.security;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class PaymentSecurityTest {

    @Test
    void normalizesCanonicalUuidAndRejectsMalformedIdentity() {
        assertThat(PaymentSecurity.requireCanonicalUserId(
                "11111111-1111-4111-8111-111111111111".toUpperCase()))
                .isEqualTo("11111111-1111-4111-8111-111111111111");
        assertThatThrownBy(() -> PaymentSecurity.requireCanonicalUserId("1"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void recognizesOnlyExplicitAdminRoles() {
        assertThat(PaymentSecurity.hasAdminRole("ROLE_ADMIN")).isTrue();
        assertThat(PaymentSecurity.hasAdminRole("user, super_admin")).isTrue();
        assertThat(PaymentSecurity.hasAdminRole("user", "USER,ROLE_ADMIN")).isTrue();
        assertThat(PaymentSecurity.hasAdminRole("moderator")).isFalse();
        assertThat(PaymentSecurity.hasAdminRole((String) null)).isFalse();
    }
}
