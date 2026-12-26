package com.loccoc.payment.controller;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.loccoc.payment.security.PaymentSecurity;
import com.loccoc.payment.service.SubscriptionService;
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
import vn.payos.PayOS;
import vn.payos.exception.WebhookException;
import vn.payos.model.webhooks.Webhook;
import vn.payos.model.webhooks.WebhookData;

import java.util.Locale;
import java.util.Map;

@RestController
@RequestMapping("/payments/webhook")
@RequiredArgsConstructor
@Slf4j
public class PayOSWebhookController {

    private final PayOS payOS;
    private final SubscriptionService subscriptionService;
    private final ObjectMapper objectMapper;

    @GetMapping("/payos")
    public ResponseEntity<Map<String, Object>> getWebhookHealth() {
        return ResponseEntity.ok(Map.of("status", "ok", "message", "PayOS Webhook endpoint is live"));
    }

    @PostMapping("/payos")
    public ResponseEntity<Map<String, Object>> handlePayOSWebhook(@RequestBody ObjectNode webhookPayload) {
        final Webhook webhook;
        try {
            webhook = objectMapper.treeToValue(webhookPayload, Webhook.class);
        } catch (JsonProcessingException | IllegalArgumentException e) {
            log.warn("Rejected malformed PayOS webhook payload");
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "Invalid webhook payload"));
        }
        if (webhook.getData() == null || webhook.getSignature() == null || webhook.getSignature().isBlank()) {
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "Invalid webhook payload"));
        }

        final WebhookData verifiedData;
        try {
            verifiedData = payOS.webhooks().verify(webhook);
        } catch (WebhookException e) {
            log.warn("Rejected PayOS webhook because signature verification failed");
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "Invalid webhook signature"));
        }

        if (verifiedData == null || verifiedData.getOrderCode() == null || verifiedData.getAmount() == null
                || verifiedData.getCode() == null || verifiedData.getCode().isBlank()) {
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "Invalid verified webhook data"));
        }

        String paymentStatus = mapPaymentStatus(verifiedData);
        subscriptionService.processPaymentWebhook(
                verifiedData.getOrderCode(),
                verifiedData.getAmount(),
                verifiedData.getReference(),
                paymentStatus
        );
        log.info("Processed PayOS webhook for orderCode {} with status {}",
                verifiedData.getOrderCode(), paymentStatus);
        return ResponseEntity.ok(Map.of("success", true, "message", "Webhook processed successfully"));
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

    @PostMapping("/confirm")
    public ResponseEntity<Map<String, Object>> confirmWebhookUrl(
            @RequestBody Map<String, String> body,
            @RequestHeader("x-user-id") String adminId,
            @RequestHeader(value = "x-user-role", required = false) String userRole,
            @RequestHeader(value = "x-user-roles", required = false) String userRoles) {
        PaymentSecurity.requireCanonicalUserId(adminId);
        if (!PaymentSecurity.hasAdminRole(userRole, userRoles)) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN)
                    .body(Map.of("success", false, "error", "Admin role is required"));
        }
        String webhookUrl = body.get("webhookUrl");
        if (webhookUrl == null || webhookUrl.isBlank()) {
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "webhookUrl is required"));
        }
        try {
            log.info("Sending PayOS webhook configuration confirmation");
            var response = payOS.webhooks().confirm(webhookUrl);
            return ResponseEntity.ok(Map.of("success", true, "message", "Webhook confirmed successfully", "data", response));
        } catch (Exception e) {
            log.error("Failed to confirm PayOS webhook configuration");
            return ResponseEntity.badRequest().body(Map.of("success", false, "error", "Unable to confirm webhook URL"));
        }
    }
}
