package com.loccoc.payment.model.dto;

import java.time.Instant;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class CheckoutResponse {
    private Long orderCode;
    private String checkoutUrl;
    private String qrCode;
    private Long amount;
    private String description;
    private Instant expiresAt;
    private String tierCode;
    private String status;

    public static CheckoutResponse fromTransaction(
            com.loccoc.payment.model.entity.PaymentTransaction transaction,
            String description
    ) {
        return fromTransaction(transaction, description, null);
    }

    public static CheckoutResponse fromTransaction(
            com.loccoc.payment.model.entity.PaymentTransaction transaction,
            String description,
            String tierCode
    ) {
        return CheckoutResponse.builder()
                .orderCode(transaction.getOrderCode())
                .checkoutUrl(transaction.getCheckoutUrl())
                .qrCode(transaction.getQrCode())
                .amount(transaction.getAmount().longValueExact())
                .description(description)
                .expiresAt(transaction.getExpiresAt())
                .tierCode(tierCode)
                .status(transaction.getStatus())
                .build();
    }
}
