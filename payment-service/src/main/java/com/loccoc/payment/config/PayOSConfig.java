package com.loccoc.payment.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import vn.payos.PayOS;
import vn.payos.core.ClientOptions;

@Configuration
public class PayOSConfig {

    @Value("${payos.client-id}")
    private String clientId;

    @Value("${payos.api-key}")
    private String apiKey;

    @Value("${payos.checksum-key}")
    private String checksumKey;

    @Bean
    public PayOS payOS() {
        return new PayOS(ClientOptions.builder().clientId(clientId).apiKey(apiKey).checksumKey(checksumKey)
                .timeoutMs(4500).maxRetries(0).build());
    }

    public boolean isConfigured() {
        return configured(clientId) && configured(apiKey) && configured(checksumKey);
    }

    private boolean configured(String value) {
        return value != null && !value.isBlank() && !value.startsWith("dummy-");
    }
}
