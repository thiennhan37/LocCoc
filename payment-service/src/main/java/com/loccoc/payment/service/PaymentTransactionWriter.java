package com.loccoc.payment.service;

import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;

@Service
@RequiredArgsConstructor
public class PaymentTransactionWriter {

    private final PaymentTransactionRepository paymentRepository;

    @Transactional
    public PaymentTransaction createPending(
            long orderCode,
            String userId,
            String idempotencyKey,
            Long tierId,
            BigDecimal amount
    ) {
        PaymentTransaction transaction = PaymentTransaction.builder()
                .orderCode(orderCode)
                .userId(userId)
                .idempotencyKey(idempotencyKey)
                .tierId(tierId)
                .amount(amount)
                .status("PENDING")
                .provider("PAYOS")
                .build();
        return paymentRepository.saveAndFlush(transaction);
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void markCheckoutCreated(Long transactionId, String checkoutUrl, String qrCode) {
        PaymentTransaction transaction = paymentRepository.findById(transactionId)
                .orElseThrow(() -> new IllegalStateException(
                        "Payment transaction disappeared before checkout link could be stored"));
        transaction.setCheckoutUrl(checkoutUrl);
        transaction.setQrCode(qrCode);
        paymentRepository.saveAndFlush(transaction);
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void markFailed(Long transactionId) {
        PaymentTransaction transaction = paymentRepository.findById(transactionId)
                .orElseThrow(() -> new IllegalStateException(
                        "Payment transaction disappeared before failure could be recorded"));
        if ("PENDING".equalsIgnoreCase(transaction.getStatus())) {
            transaction.setStatus("FAILED");
            paymentRepository.saveAndFlush(transaction);
        }
    }
}
