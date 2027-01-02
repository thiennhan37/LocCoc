package com.loccoc.payment.controller;

import com.loccoc.payment.model.dto.ApiResponse;
import com.loccoc.payment.model.entity.UserSubscription;
import com.loccoc.payment.service.BillingIdentity;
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
    private final BillingIdentity identity;

    @GetMapping("/plans")
    public ApiResponse<List<SubscriptionService.Plan>> plans(
            @RequestHeader(value = "Authorization", required = false) String bearer) {
        identity.requireAccount(bearer);
        return ApiResponse.ok(subscriptions.availablePlans());
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<UserSubscription>> getMySubscription(
            @RequestHeader(value = "Authorization", required = false) String bearer) {
        var subscription = subscriptions.getActiveSubscription(identity.requireAccount(bearer).id()).orElse(null);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(ApiResponse.ok(subscription));
    }

    @GetMapping("/history")
    public ResponseEntity<ApiResponse<List<UserSubscription>>> getMyHistory(
            @RequestHeader(value = "Authorization", required = false) String bearer) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(ApiResponse.ok(subscriptions.getUserSubscriptions(identity.requireAccount(bearer).id())));
    }
}
