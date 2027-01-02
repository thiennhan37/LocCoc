package com.loccoc.payment.controller;

import com.loccoc.payment.model.dto.ApiResponse;
import com.loccoc.payment.model.dto.TierCatalogResponse;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.security.PaymentSecurity;
import com.loccoc.payment.service.BillingIdentity;
import com.loccoc.payment.service.PayOSPaymentService;
import com.loccoc.payment.service.SubscriptionService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/subscriptions")
@RequiredArgsConstructor
public class SubscriptionController {
    private final SubscriptionService subscriptions;
    private final PayOSPaymentService paymentService;
    private final BillingIdentity identity;

    @GetMapping("/tiers")
    public ResponseEntity<ApiResponse<List<TierCatalogResponse>>> getAvailableTiers(
            @RequestHeader("x-user-id") String userId) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(ApiResponse.ok(paymentService.getAvailableTiers(userId)));
    }

    @GetMapping("/plans")
    public ResponseEntity<ApiResponse<List<SubscriptionService.Plan>>> plans(
            @RequestHeader(value = "Authorization", required = false) String bearer) {
        identity.requireAccount(bearer);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(ApiResponse.ok(subscriptions.availablePlans()));
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<UserSubscription>> getMySubscription(
            @RequestHeader(value = "Authorization", required = false) String bearer,
            @RequestHeader(value = "x-user-id", required = false) String gatewayUserId) {
        String userId = resolveUserId(bearer, gatewayUserId);
        UserSubscription subscription = subscriptions.getActiveSubscription(userId).orElse(null);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(subscription == null
                        ? ApiResponse.ok(null, "No active subscription found")
                        : ApiResponse.ok(subscription));
    }

    @GetMapping("/history")
    public ResponseEntity<ApiResponse<List<UserSubscription>>> getMyHistory(
            @RequestHeader(value = "Authorization", required = false) String bearer,
            @RequestHeader(value = "x-user-id", required = false) String gatewayUserId) {
        String userId = resolveUserId(bearer, gatewayUserId);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(ApiResponse.ok(subscriptions.getUserSubscriptions(userId)));
    }

    private String resolveUserId(String bearer, String gatewayUserId) {
        if (bearer != null && !bearer.isBlank()) {
            return identity.requireAccount(bearer).id();
        }
        return PaymentSecurity.requireCanonicalUserId(gatewayUserId);
    }
}
