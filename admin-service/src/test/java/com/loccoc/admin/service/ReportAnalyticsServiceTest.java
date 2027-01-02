package com.loccoc.admin.service;

import com.loccoc.admin.model.dto.DashboardOverviewResponse;
import com.loccoc.admin.model.dto.TierDistributionResponse;
import com.loccoc.admin.repository.AuditLogRepository;
import com.loccoc.admin.repository.SystemReportRepository;
import com.loccoc.admin.repository.TierRepository;
import com.loccoc.admin.repository.UserSubscriptionRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.math.BigDecimal;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class ReportAnalyticsServiceTest {

    @Mock
    private TierRepository tierRepository;
    @Mock
    private UserSubscriptionRepository subscriptionRepository;
    @Mock
    private SystemReportRepository reportRepository;
    @Mock
    private AuditLogRepository auditLogRepository;

    private ReportAnalyticsService service;

    @BeforeEach
    void setUp() {
        service = new ReportAnalyticsService(
                tierRepository, subscriptionRepository, reportRepository, auditLogRepository);
    }

    @Test
    void usesAggregateQueriesAndReturnsMonthlyRevenue() {
        when(tierRepository.count()).thenReturn(3L);
        when(tierRepository.countByIsActiveTrue()).thenReturn(2L);
        when(subscriptionRepository.count()).thenReturn(9L);
        when(subscriptionRepository.countCurrentActivePaidSubscriptions(any())).thenReturn(5L);
        when(subscriptionRepository.countActiveSubscriptionsGroupedByTier(any()))
                .thenReturn(List.<Object[]>of(new Object[]{"PRO", "Pro", new BigDecimal("1000.00"), 5L}));
        when(subscriptionRepository.sumMonthlyRevenueFromCurrentPaidSubscriptions(any()))
                .thenReturn(new BigDecimal("166.666"));
        when(reportRepository.countByStatus("PENDING")).thenReturn(2L);
        when(auditLogRepository.count()).thenReturn(11L);

        DashboardOverviewResponse overview = service.getDashboardOverview();

        assertThat(overview.getTotalTiers()).isEqualTo(3L);
        assertThat(overview.getActiveTiers()).isEqualTo(2L);
        assertThat(overview.getTotalSubscriptions()).isEqualTo(9L);
        assertThat(overview.getActiveSubscriptions()).isEqualTo(5L);
        assertThat(overview.getPendingReports()).isEqualTo(2L);
        assertThat(overview.getTotalAuditLogs()).isEqualTo(11L);
        assertThat(overview.getEstimatedMonthlyRevenue()).isEqualByComparingTo("166.67");
        assertThat(overview.getSubscriptionsByTier()).containsEntry("PRO", 5L);
        verify(subscriptionRepository).countCurrentActivePaidSubscriptions(any());
        verify(subscriptionRepository).sumMonthlyRevenueFromCurrentPaidSubscriptions(any());
        verify(tierRepository, never()).findAll();
        verify(subscriptionRepository, never()).findAll();
    }

    @Test
    void buildsTierDistributionFromAGroupedRepositoryQuery() {
        when(tierRepository.countCurrentActiveSubscriptionsByTier(any())).thenReturn(List.<Object[]>of(
                new Object[]{"FREE", "Free", BigDecimal.ZERO, 2L, 3650, true},
                new Object[]{"PRO", "Pro", new BigDecimal("1000.00"), 3L, 30, true},
                new Object[]{"VIP", "VIP", new BigDecimal("89000.00"), 5L, 30, true}
        ));

        List<TierDistributionResponse> result = service.getTierDistribution();

        assertThat(result).hasSize(3);
        assertThat(result.get(0).getTierCode()).isEqualTo("FREE");
        assertThat(result.get(0).getTierName()).isEqualTo("Free");
        assertThat(result.get(0).getPrice()).isEqualByComparingTo(BigDecimal.ZERO);
        assertThat(result.get(0).getUserCount()).isEqualTo(2L);
        assertThat(result.get(0).getPercentage()).isEqualTo(20.0);
        assertThat(result.get(0).getMonthlyRevenue()).isEqualByComparingTo(BigDecimal.ZERO);
        assertThat(result.get(1).getTierCode()).isEqualTo("PRO");
        assertThat(result.get(1).getTierName()).isEqualTo("Pro");
        assertThat(result.get(1).getPrice()).isEqualByComparingTo("1000.00");
        assertThat(result.get(1).getUserCount()).isEqualTo(3L);
        assertThat(result.get(1).getPercentage()).isEqualTo(30.0);
        assertThat(result.get(1).getMonthlyRevenue()).isEqualByComparingTo("3000.00");
        assertThat(result.get(2).getTierCode()).isEqualTo("VIP");
        assertThat(result.get(2).getUserCount()).isEqualTo(5L);
        assertThat(result.get(2).getPercentage()).isEqualTo(50.0);
        assertThat(result.get(2).getMonthlyRevenue()).isEqualByComparingTo("445000.00");
        verify(tierRepository, never()).findAll();
        verify(subscriptionRepository, never()).findAll();
    }

    @Test
    void assignsZeroPercentageWhenGroupedTiersHaveNoActiveSubscriptions() {
        when(tierRepository.countCurrentActiveSubscriptionsByTier(any())).thenReturn(List.<Object[]>of(
                new Object[]{"FREE", "Free", BigDecimal.ZERO, 0L, 3650, true}
        ));

        List<TierDistributionResponse> result = service.getTierDistribution();

        assertThat(result).hasSize(1);
        assertThat(result.get(0).getUserCount()).isZero();
        assertThat(result.get(0).getPercentage()).isZero();
        assertThat(result.get(0).getMonthlyRevenue()).isEqualByComparingTo(BigDecimal.ZERO);
    }
}
