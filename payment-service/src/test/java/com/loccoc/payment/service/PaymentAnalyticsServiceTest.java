package com.loccoc.payment.service;

import com.loccoc.payment.repository.PaymentTransactionRepository;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class PaymentAnalyticsServiceTest {

    @Test
    void buildsDailySeriesAndTodayMetricsFromPaymentAggregates() {
        PaymentTransactionRepository repository = mock(PaymentTransactionRepository.class);
        PaymentAnalyticsService service = new PaymentAnalyticsService(repository);
        LocalDate today = LocalDate.now();

        when(repository.countByCreatedAtGreaterThanEqualAndCreatedAtLessThan(any(), any())).thenReturn(5L);
        when(repository.countByStatusAndCreatedAtGreaterThanEqualAndCreatedAtLessThan(
                eq("SUCCESS"), any(), any())).thenReturn(2L);
        when(repository.countByStatusAndCreatedAtGreaterThanEqualAndCreatedAtLessThan(
                eq("FAILED"), any(), any())).thenReturn(1L);
        when(repository.countByStatusAndCreatedAtGreaterThanEqualAndCreatedAtLessThan(
                eq("PENDING"), any(), any())).thenReturn(2L);
        when(repository.sumSuccessfulAmountUpdatedBetween(any(), any()))
                .thenReturn(new BigDecimal("178000"));
        when(repository.sumSuccessfulRevenueByUpdatedDay(any(), any())).thenReturn(List.<Object[]>of(
                new Object[]{today.getYear(), today.getMonthValue(), today.getDayOfMonth(),
                        new BigDecimal("178000"), 2L}
        ));

        var result = service.getDashboardAnalytics(7);

        assertThat(result.todayTransactions()).isEqualTo(5L);
        assertThat(result.todaySuccessfulTransactions()).isEqualTo(2L);
        assertThat(result.todayFailedTransactions()).isEqualTo(1L);
        assertThat(result.todayPendingTransactions()).isEqualTo(2L);
        assertThat(result.todayRevenue()).isEqualByComparingTo("178000.00");
        assertThat(result.todaySuccessRate()).isEqualByComparingTo("40.00");
        assertThat(result.dailyRevenue()).hasSize(7);
        assertThat(result.dailyRevenue().get(0).revenue()).isEqualByComparingTo(BigDecimal.ZERO);
        assertThat(result.dailyRevenue().get(6).date()).isEqualTo(today.toString());
        assertThat(result.dailyRevenue().get(6).transactions()).isEqualTo(2L);
    }

    @Test
    void rejectsUnsupportedChartRanges() {
        PaymentAnalyticsService service = new PaymentAnalyticsService(mock(PaymentTransactionRepository.class));

        assertThatThrownBy(() -> service.getDashboardAnalytics(6))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("days must be between 7 and 90");
    }
}
