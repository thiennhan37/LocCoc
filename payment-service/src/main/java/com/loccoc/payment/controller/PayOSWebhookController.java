package com.loccoc.payment.controller;

import com.loccoc.payment.config.PayOSConfig;
import com.loccoc.payment.service.BillingIdentity;
import com.loccoc.payment.service.SubscriptionService;
import java.util.Map;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import vn.payos.PayOS;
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

    @GetMapping("/payos")
    public Map<String, String> health() {
        return Map.of("status", "ok");
    }

    @PostMapping("/payos")
    public ResponseEntity<Map<String, Object>> handlePayOSWebhook(@RequestBody Webhook webhook) {
        requirePayOS();
        final WebhookData data;
        try {
            data = payOS.webhooks().verify(webhook);
        } catch (RuntimeException error) {
            log.warn("Rejected invalid PayOS webhook ({})", error.getClass().getSimpleName());
            return ResponseEntity.badRequest().body(Map.of("success", false));
        }
        if (data != null && "00".equals(data.getCode()) && "VND".equals(data.getCurrency())) {
            subscriptions.processSuccessfulPayment(data.getOrderCode(), data.getAmount(), data.getPaymentLinkId(), data.getReference());
        }
        return ResponseEntity.ok(Map.of("success", true));
    }

    @PostMapping("/confirm")
    public ResponseEntity<Map<String, Object>> confirmWebhookUrl(
            @RequestHeader(value = "Authorization", required = false) String bearer,
            @RequestBody Map<String, String> body) {
        if (!"admin".equals(identity.requireAccount(bearer).role())) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Administrator role required");
        }
        requirePayOS();
        String url = body.get("webhookUrl");
        if (url == null || url.isBlank()) {
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "webhookUrl is required"));
        }
        try {
            var response = payOS.webhooks().confirm(url);
            return ResponseEntity.ok(Map.of("success", true, "data", response));
        } catch (RuntimeException error) {
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "PayOS could not confirm the webhook"));
        }
    }

    private void requirePayOS() {
        if (!configuration.isConfigured()) {
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "PayOS is not configured");
        }
    }
}
