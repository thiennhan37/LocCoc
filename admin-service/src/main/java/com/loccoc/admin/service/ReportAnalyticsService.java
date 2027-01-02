package com.loccoc.admin.service;

import com.loccoc.admin.model.dto.DashboardOverviewResponse;
import com.loccoc.admin.model.dto.TierDistributionResponse;
import com.loccoc.admin.repository.AuditLogRepository;
import com.loccoc.admin.repository.SystemReportRepository;
import com.loccoc.admin.repository.TierRepository;
import com.loccoc.admin.repository.UserSubscriptionRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.math.RoundingMode;

@Service
@RequiredArgsConstructor
public class ReportAnalyticsService {

    private final TierRepository tierRepository;
    private final UserSubscriptionRepository subscriptionRepository;
    private final SystemReportRepository reportRepository;
    private final AuditLogRepository auditLogRepository;

    public DashboardOverviewResponse getDashboardOverview() {
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);

        long totalTiers = tierRepository.count();
        long activeTiers = tierRepository.countByIsActiveTrue();
        long totalSubs = subscriptionRepository.count();
        long activeSubs = subscriptionRepository.countCurrentActivePaidSubscriptions(now);
        long pendingReports = reportRepository.countByStatus("PENDING");
        long totalLogs = auditLogRepository.count();

        Map<String, Long> subsByTier = new HashMap<>();
        List<Object[]> grouped = subscriptionRepository.countActiveSubscriptionsGroupedByTier(now);
        for (Object[] row : grouped) {
            String code = (String) row[0];
            long count = ((Number) row[3]).longValue();
            subsByTier.put(code, count);
        }
        BigDecimal estimatedRevenue = subscriptionRepository
                .sumMonthlyRevenueFromCurrentPaidSubscriptions(now)
                .setScale(2, RoundingMode.HALF_UP);

        return DashboardOverviewResponse.builder()
                .totalTiers(totalTiers)
                .activeTiers(activeTiers)
                .totalSubscriptions(totalSubs)
                .activeSubscriptions(activeSubs)
                .pendingReports(pendingReports)
                .totalAuditLogs(totalLogs)
                .estimatedMonthlyRevenue(estimatedRevenue)
                .subscriptionsByTier(subsByTier)
                .build();
    }

    public List<TierDistributionResponse> getTierDistribution() {
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        List<Object[]> distribution = tierRepository.countCurrentActiveSubscriptionsByTier(now);
        long totalActive = 0L;
        for (Object[] row : distribution) {
            totalActive += ((Number) row[3]).longValue();
        }

        List<TierDistributionResponse> result = new java.util.ArrayList<>(distribution.size());
        for (Object[] row : distribution) {
            String tierCode = (String) row[0];
            String tierName = (String) row[1];
            BigDecimal price = (BigDecimal) row[2];
            long count = ((Number) row[3]).longValue();
            int durationDays = ((Number) row[4]).intValue();
            boolean tierActive = Boolean.TRUE.equals(row[5]);
            double percentage = totalActive > 0 ? ((double) count / totalActive) * 100.0 : 0.0;
            BigDecimal monthlyRevenue = BigDecimal.ZERO;
            if (tierActive && price.signum() > 0 && durationDays > 0
                    && !"FREE".equalsIgnoreCase(tierCode)) {
                monthlyRevenue = price.multiply(BigDecimal.valueOf(30))
                        .multiply(BigDecimal.valueOf(count))
                        .divide(BigDecimal.valueOf(durationDays), 2, RoundingMode.HALF_UP);
            }

            result.add(TierDistributionResponse.builder()
                    .tierCode(tierCode)
                    .tierName(tierName)
                    .price(price)
                    .userCount(count)
                    .percentage(Math.round(percentage * 100.0) / 100.0)
                    .monthlyRevenue(monthlyRevenue)
                    .build());
        }

        return result;
    }
}
