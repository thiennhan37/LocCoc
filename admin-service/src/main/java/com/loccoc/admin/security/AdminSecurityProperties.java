package com.loccoc.admin.security;

import lombok.Getter;
import lombok.Setter;
import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "admin.security")
@Getter
@Setter
public class AdminSecurityProperties {
    /**
     * Optional shared secret enforced against x-internal-gateway-secret when configured.
     */
    private String internalGatewaySecret = "";
}
