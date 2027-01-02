package com.loccoc.payment.controller;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.loccoc.payment.config.PayOSConfig;
import com.loccoc.payment.service.BillingIdentity;
import com.loccoc.payment.service.SubscriptionService;
import java.util.Locale;
import java.util.Map;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;
import vn.payos.PayOS;
import vn.payos.exception.WebhookException;
import vn.payos.model.webhooks.Webhook;
import vn.payos.model.webhooks.WebhookData;

@RestController
@RequestMapping("/payments/webhook")
@RequiredArgsConstructor
@Slf4j
public class PayOSWebhookController {
    private final PayOS payOS;
    private final PayOSConfig configuration;
    private final SubscriptionService subscriptions;
    private final BillingIdentity identity;
    private final ObjectMapper objectMapper;

    @GetMapping("/payos")
    public Map<String, String> health() {
        return Map.of("status", "ok");
    }

    @PostMapping("/payos")
    public ResponseEntity<Map<String, Object>> handlePayOSWebhook(@RequestBody ObjectNode webhookPayload) {
        if (!configuration.isConfigured()) {
            return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                    .body(Map.of("success", false, "error", "PayOS is not configured"));
        }

        final Webhook webhook;
        try {
            webhook = objectMapper.treeToValue(webhookPayload, Webhook.class);
        } catch (JsonProcessingException | IllegalArgumentException error) {
            log.warn("Rejected malformed PayOS webhook payload");
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "Invalid webhook payload"));
        }
        if (webhook.getData() == null || webhook.getSignature() == null || webhook.getSignature().isBlank()) {
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "Invalid webhook payload"));
        }

        final WebhookData verifiedData;
        try {
            verifiedData = payOS.webhooks().verify(webhook);
        } catch (WebhookException error) {
            log.warn("Rejected PayOS webhook because signature verification failed");
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "Invalid webhook signature"));
        }

        if (verifiedData == null || verifiedData.getOrderCode() == null || verifiedData.getAmount() == null
                || verifiedData.getCode() == null || verifiedData.getCode().isBlank()
                || !"VND".equals(verifiedData.getCurrency())) {
            return ResponseEntity.badRequest()
                    .body(Map.of("success", false, "error", "Invalid verified webhook data"));
        }

        String paymentStatus = mapPaymentStatus(verifiedData);
        subscriptions.processPaymentWebhook(
                verifiedData.getOrderCode(),
                verifiedData.getAmount(),
                verifiedData.getReference(),
                paymentStatus
        );
        log.info("Processed PayOS webhook for orderCode {} with status {}",
                verifiedData.getOrderCode(), paymentStatus);
        return ResponseEntity.ok(Map.of("success", true, "message", "Webhook processed successfully"));
    }

    @PostMapping("/confirm")
    public ResponseEntity<Map<String, Object>> confirmWebhookUrl(
            @RequestHeader(value = "Authorization", required = false) String bearer,
            @RequestBody Map<String, String> body) {
        if (!"admin".equalsIgnoreCase(identity.requireAccount(bearer).role())) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Administrator role required");
        }
        if (!configuration.isConfigured()) {
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "PayOS is not configured");
        }
        String webhookUrl = body.get("webhookUrl");
        if (webhookUrl == null || webhookUrl.isBlank()) {
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "webhookUrl is required"));
        }
        try {
            var response = payOS.webhooks().confirm(webhookUrl);
            return ResponseEntity.ok(Map.of("success", true, "data", response));
        } catch (RuntimeException error) {
            log.error("Failed to confirm PayOS webhook configuration", error);
            return ResponseEntity.badRequest()
                    .body(Map.of("success", false, "error", "PayOS could not confirm the webhook"));
        }
    }

    private String mapPaymentStatus(WebhookData verifiedData) {
        String code = verifiedData.getCode().trim().toUpperCase(Locale.ROOT);
        if ("00".equals(code)) {
            return "SUCCESS";
        }
        String description = verifiedData.getDesc() == null
                ? ""
                : verifiedData.getDesc().trim().toUpperCase(Locale.ROOT);
        if (code.contains("CANCEL")
                || description.contains("CANCEL")
                || description.contains("HUY")
                || description.contains("HỦY")) {
            return "CANCELLED";
        }
        return "FAILED";
    }
}
