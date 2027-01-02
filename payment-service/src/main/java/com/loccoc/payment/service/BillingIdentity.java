package com.loccoc.payment.service;

import com.fasterxml.jackson.databind.JsonNode;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestClientResponseException;
import org.springframework.web.server.ResponseStatusException;

@Component
public class BillingIdentity {
    public record Account(String id, String role) {}

    private final RestClient auth;
    public BillingIdentity(@Value("${AUTH_SERVICE_URL:http://127.0.0.1:8000}") String url) {
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(2000);
        factory.setReadTimeout(3000);
        this.auth = RestClient.builder().baseUrl(url).requestFactory(factory).build();
    }

    public Account requireAccount(String authorization) {
        if (authorization == null || !authorization.startsWith("Bearer ")) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Sign in to continue");
        }
        try {
            var result = auth.get().uri("/auth/me")
                    .header("Authorization", authorization)
                    .retrieve().body(JsonNode.class);
            if (result == null) throw unavailable();
            return new Account(UUID.fromString(result.path("userId").asText()).toString(), result.path("role").asText());
        } catch (RestClientResponseException error) {
            if (error.getStatusCode().value() == 401) {
                throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Sign in to continue");
            }
            if (error.getStatusCode().value() == 403) {
                throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Access denied");
            }
            throw unavailable();
        } catch (RestClientException | IllegalArgumentException error) {
            throw unavailable();
        }
    }

    private ResponseStatusException unavailable() {
        return new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "Unable to verify your session");
    }
}
