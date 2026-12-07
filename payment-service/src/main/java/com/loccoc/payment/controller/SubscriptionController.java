package com.loccoc.payment.controller;

import com.loccoc.payment.model.dto.ApiResponse;
import com.loccoc.payment.model.dto.TierCatalogResponse;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.service.PayOSPaymentService;
import com.loccoc.payment.service.SubscriptionService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/subscriptions")
@RequiredArgsConstructor
public class SubscriptionController {

    private final SubscriptionService subscriptionService;
    private final PayOSPaymentService paymentService;

    @GetMapping("/tiers")
    public ResponseEntity<ApiResponse<List<TierCatalogResponse>>> getAvailableTiers(
            @RequestHeader("x-user-id") String userId) {
        return ResponseEntity.ok(ApiResponse.ok(paymentService.getAvailableTiers(userId)));
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<UserSubscription>> getMySubscription(
            @RequestHeader(value = "x-user-id") String userId) {
        return subscriptionService.getActiveSubscription(userId)
                .map(sub -> ResponseEntity.ok(ApiResponse.ok(sub)))
                .orElseGet(() -> ResponseEntity.ok(ApiResponse.ok(null, "No active subscription found")));
    }

    @GetMapping("/history")
    public ResponseEntity<ApiResponse<List<UserSubscription>>> getMyHistory(
            @RequestHeader(value = "x-user-id") String userId) {
        return ResponseEntity.ok(ApiResponse.ok(subscriptionService.getUserSubscriptions(userId)));
    }
}
