package com.loccoc.payment.service;

import com.loccoc.payment.model.dto.PaymentAnalyticsResponse;
import com.loccoc.payment.model.dto.PaymentAnalyticsResponse.DailyPaymentRevenue;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

@Service
@RequiredArgsConstructor
public class PaymentAnalyticsService {

    private final PaymentTransactionRepository paymentRepository;

    @Transactional(readOnly = true)
    public PaymentAnalyticsResponse getDashboardAnalytics(int days) {
        if (days < 7 || days > 90) {
            throw new IllegalArgumentException("days must be between 7 and 90");
        }

        LocalDate today = LocalDate.now();
        LocalDate firstDay = today.minusDays(days - 1L);
        LocalDateTime todayStart = today.atStartOfDay();
        LocalDateTime tomorrowStart = today.plusDays(1).atStartOfDay();
        LocalDateTime chartStart = firstDay.atStartOfDay();

        long todayTransactions = paymentRepository
                .countByCreatedAtGreaterThanEqualAndCreatedAtLessThan(todayStart, tomorrowStart);
        long successfulToday = paymentRepository
                .countByStatusAndCreatedAtGreaterThanEqualAndCreatedAtLessThan(
                        "SUCCESS", todayStart, tomorrowStart);
        long failedToday = paymentRepository
                .countByStatusAndCreatedAtGreaterThanEqualAndCreatedAtLessThan(
                        "FAILED", todayStart, tomorrowStart);
        long pendingToday = paymentRepository
                .countByStatusAndCreatedAtGreaterThanEqualAndCreatedAtLessThan(
                        "PENDING", todayStart, tomorrowStart);
        BigDecimal todayRevenue = paymentRepository
                .sumSuccessfulAmountUpdatedBetween(todayStart, tomorrowStart)
                .setScale(2, RoundingMode.HALF_UP);

        BigDecimal successRate = todayTransactions == 0
                ? null
                : BigDecimal.valueOf(successfulToday)
                        .multiply(BigDecimal.valueOf(100))
                        .divide(BigDecimal.valueOf(todayTransactions), 2, RoundingMode.HALF_UP);

        Map<LocalDate, DailyPaymentRevenue> revenueByDate = new HashMap<>();
        for (Object[] row : paymentRepository.sumSuccessfulRevenueByUpdatedDay(chartStart, tomorrowStart)) {
            LocalDate date = LocalDate.of(
                    ((Number) row[0]).intValue(),
                    ((Number) row[1]).intValue(),
                    ((Number) row[2]).intValue()
            );
            revenueByDate.put(date, new DailyPaymentRevenue(
                    date.toString(),
                    ((BigDecimal) row[3]).setScale(2, RoundingMode.HALF_UP),
                    ((Number) row[4]).longValue()
            ));
        }

        List<DailyPaymentRevenue> dailyRevenue = new ArrayList<>(days);
        for (LocalDate date = firstDay; !date.isAfter(today); date = date.plusDays(1)) {
            dailyRevenue.add(revenueByDate.getOrDefault(
                    date,
                    new DailyPaymentRevenue(date.toString(), BigDecimal.ZERO.setScale(2), 0)
            ));
        }

        return new PaymentAnalyticsResponse(
                todayTransactions,
                successfulToday,
                failedToday,
                pendingToday,
                todayRevenue,
                successRate,
                List.copyOf(dailyRevenue)
        );
    }
}
