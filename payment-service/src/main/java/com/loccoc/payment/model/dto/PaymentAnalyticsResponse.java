package com.loccoc.payment.model.dto;

import java.math.BigDecimal;
import java.util.List;

public record PaymentAnalyticsResponse(
        long todayTransactions,
        long todaySuccessfulTransactions,
        long todayFailedTransactions,
        long todayPendingTransactions,
        BigDecimal todayRevenue,
        BigDecimal todaySuccessRate,
        List<DailyPaymentRevenue> dailyRevenue
) {
    public record DailyPaymentRevenue(
            String date,
            BigDecimal revenue,
            long transactions
    ) {
    }
}
