package com.loccoc.payment.controller;

import com.loccoc.payment.model.dto.ApiResponse;
import com.loccoc.payment.model.dto.PaymentAnalyticsResponse;
import com.loccoc.payment.security.PaymentSecurity;
import com.loccoc.payment.service.PaymentAnalyticsService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/payments/admin")
@RequiredArgsConstructor
public class PaymentAnalyticsController {

    private final PaymentAnalyticsService analyticsService;

    @GetMapping("/analytics")
    public ResponseEntity<ApiResponse<PaymentAnalyticsResponse>> getDashboardAnalytics(
            @RequestHeader("x-user-id") String userId,
            @RequestHeader(value = "x-user-role", required = false) String userRole,
            @RequestHeader(value = "x-user-roles", required = false) String userRoles,
            @RequestParam(defaultValue = "30") int days
    ) {
        PaymentSecurity.requireCanonicalUserId(userId);
        if (!PaymentSecurity.hasAdminRole(userRole, userRoles)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Administrator role required");
        }
        return ResponseEntity.ok(ApiResponse.ok(analyticsService.getDashboardAnalytics(days)));
    }
}
