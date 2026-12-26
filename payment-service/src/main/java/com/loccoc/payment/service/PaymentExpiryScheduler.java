package com.loccoc.payment.service;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Instant;
import java.time.LocalDateTime;

@Component
@RequiredArgsConstructor
@Slf4j
public class PaymentExpiryScheduler {

    private final PaymentTransactionWriter transactionWriter;

    @Value("${payment.checkout.expiration-minutes:15}")
    private long checkoutExpirationMinutes = 15;

    @Scheduled(fixedDelayString = "${payment.checkout.expiry-scan-delay-ms:10000}")
    public void failExpiredPayments() {
        Instant now = Instant.now();
        int failedCount = transactionWriter.markExpiredPendingPayments(
                now,
                LocalDateTime.now().minusMinutes(checkoutExpirationMinutes)
        );
        if (failedCount > 0) {
            log.info("Marked {} expired pending payment(s) as FAILED", failedCount);
        }
    }
}
