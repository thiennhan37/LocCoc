package com.loccoc.payment.controller;

import com.loccoc.payment.model.dto.ApiResponse;
import com.loccoc.payment.model.dto.CheckoutResponse;
import com.loccoc.payment.model.dto.CreateCheckoutRequest;
import com.loccoc.payment.model.dto.PaymentTransactionResponse;
import com.loccoc.payment.security.PaymentSecurity;
import com.loccoc.payment.service.BillingIdentity;
import com.loccoc.payment.service.PayOSPaymentService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.Optional;
import java.util.UUID;

@RestController
@RequestMapping("/payments")
@RequiredArgsConstructor
public class PaymentController {
    private final PayOSPaymentService paymentService;
    private final BillingIdentity identity;

    @PostMapping("/create-checkout")
    public ResponseEntity<ApiResponse<CheckoutResponse>> createCheckout(
            @RequestHeader(value = "Authorization", required = false) String bearer,
            @RequestHeader(value = "Idempotency-Key", required = false) String idempotencyKey,
            @Valid @RequestBody CreateCheckoutRequest request) {
        String userId = identity.requireAccount(bearer).id();
        String effectiveIdempotencyKey = idempotencyKey == null || idempotencyKey.isBlank()
                ? UUID.randomUUID().toString()
                : idempotencyKey;
        CheckoutResponse response = paymentService.createCheckout(
                userId,
                request.getTierId(),
                effectiveIdempotencyKey
        );
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(ApiResponse.ok(response, "Checkout link created successfully"));
    }

    @GetMapping("/current")
    public ResponseEntity<ApiResponse<CheckoutResponse>> current(
            @RequestHeader(value = "Authorization", required = false) String bearer) {
        CheckoutResponse order = paymentService.current(identity.requireAccount(bearer).id()).orElse(null);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(ApiResponse.ok(order));
    }

    @GetMapping(value = {"/success", "/cancel"}, produces = MediaType.TEXT_PLAIN_VALUE)
    public String returnToApp() {
        return "Quay lại ứng dụng LocCoc để kiểm tra trạng thái giao dịch.";
    }

    @GetMapping("/{orderCode}")
    public ResponseEntity<ApiResponse<PaymentTransactionResponse>> getPayment(
            @PathVariable Long orderCode,
            @RequestHeader("x-user-id") String userId,
            @RequestHeader(value = "x-user-role", required = false) String userRole,
            @RequestHeader(value = "x-user-roles", required = false) String userRoles,
            @RequestParam(defaultValue = "false") boolean verifyProvider) {
        Optional<PaymentTransactionResponse> payment = paymentService.getPayment(
                orderCode,
                userId,
                PaymentSecurity.hasAdminRole(userRole, userRoles),
                verifyProvider
        );
        return payment
                .map(response -> ResponseEntity.ok(ApiResponse.ok(response)))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiResponse.error(404, "Payment not found")));
    }

    @PostMapping("/{orderCode}/cancel")
    public ResponseEntity<ApiResponse<PaymentTransactionResponse>> cancelPayment(
            @PathVariable Long orderCode,
            @RequestHeader("x-user-id") String userId) {
        return paymentService.cancelPayment(orderCode, userId)
                .map(response -> ResponseEntity.ok(ApiResponse.ok(response, "Payment cancellation processed")))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiResponse.error(404, "Payment not found")));
    }

    @GetMapping("/history")
    public ResponseEntity<ApiResponse<Page<PaymentTransactionResponse>>> getPaymentHistory(
            @RequestHeader("x-user-id") String userId,
            @RequestHeader(value = "x-user-role", required = false) String userRole,
            @RequestHeader(value = "x-user-roles", required = false) String userRoles,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        if (page < 0 || size < 1 || size > 100) {
            throw new IllegalArgumentException("page must be >= 0 and size must be between 1 and 100");
        }
        Page<PaymentTransactionResponse> history = paymentService.getPaymentHistory(
                userId,
                PaymentSecurity.hasAdminRole(userRole, userRoles),
                PageRequest.of(page, size, Sort.by(Sort.Direction.DESC, "createdAt"))
        );
        return ResponseEntity.ok(ApiResponse.ok(history));
    }
}
