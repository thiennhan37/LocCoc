package com.loccoc.payment.controller;

import com.loccoc.payment.model.dto.ApiResponse;
import com.loccoc.payment.model.dto.CheckoutResponse;
import com.loccoc.payment.model.dto.CreateCheckoutRequest;
import com.loccoc.payment.service.BillingIdentity;
import com.loccoc.payment.service.PayOSPaymentService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/payments")
@RequiredArgsConstructor
public class PaymentController {
    private final PayOSPaymentService payments;
    private final BillingIdentity identity;

    @PostMapping("/create-checkout")
    public ResponseEntity<ApiResponse<CheckoutResponse>> createCheckout(
            @RequestHeader(value = "Authorization", required = false) String bearer,
            @Valid @RequestBody CreateCheckoutRequest request) {
        var response = payments.createCheckout(identity.requireAccount(bearer).id(), request.getTierId());
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(ApiResponse.ok(response));
    }

    @GetMapping("/current")
    public ResponseEntity<ApiResponse<CheckoutResponse>> current(
            @RequestHeader(value = "Authorization", required = false) String bearer) {
        var order = payments.current(identity.requireAccount(bearer).id()).orElse(null);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(ApiResponse.ok(order));
    }

    @GetMapping(value = {"/success", "/cancel"}, produces = MediaType.TEXT_PLAIN_VALUE)
    public String returnToApp() {
        return "Quay lại ứng dụng LocCoc để kiểm tra trạng thái giao dịch.";
    }
}
