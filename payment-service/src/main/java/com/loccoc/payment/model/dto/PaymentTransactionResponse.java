package com.loccoc.payment.model.dto;

import com.loccoc.payment.model.entity.PaymentTransaction;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDateTime;

public record PaymentTransactionResponse(
        Long orderCode,
        String userId,
        Long tierId,
        BigDecimal amount,
        String provider,
        String paymentReference,
        String status,
        Instant expiresAt,
        LocalDateTime createdAt,
        LocalDateTime updatedAt
) {
    public static PaymentTransactionResponse fromEntity(PaymentTransaction transaction) {
        return new PaymentTransactionResponse(
                transaction.getOrderCode(),
                transaction.getUserId(),
                transaction.getTierId(),
                transaction.getAmount(),
                transaction.getProvider(),
                transaction.getPaymentReference(),
                transaction.getStatus(),
                transaction.getExpiresAt(),
                transaction.getCreatedAt(),
                transaction.getUpdatedAt()
        );
    }
}
