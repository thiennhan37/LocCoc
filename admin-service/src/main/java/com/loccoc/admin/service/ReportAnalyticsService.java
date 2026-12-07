package com.loccoc.admin.service;

import com.loccoc.admin.model.dto.DashboardOverviewResponse;
import com.loccoc.admin.model.dto.TierDistributionResponse;
import com.loccoc.admin.model.entity.Tier;
import com.loccoc.admin.repository.AuditLogRepository;
import com.loccoc.admin.repository.SystemReportRepository;
import com.loccoc.admin.repository.TierRepository;
import com.loccoc.admin.repository.UserSubscriptionRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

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
        long activeSubs = subscriptionRepository.countByStatusAndEndDateAfter("ACTIVE", now);
        long pendingReports = reportRepository.countByStatus("PENDING");
        long totalLogs = auditLogRepository.count();

        Map<String, Long> subsByTier = new HashMap<>();
        BigDecimal estimatedRevenue = BigDecimal.ZERO;

        List<Object[]> grouped = subscriptionRepository.countActiveSubscriptionsGroupedByTier(now);
        for (Object[] row : grouped) {
            String code = (String) row[0];
            BigDecimal price = (BigDecimal) row[2];
            long count = ((Number) row[3]).longValue();
            subsByTier.put(code, count);
            if (price != null && count > 0) {
                estimatedRevenue = estimatedRevenue.add(price.multiply(BigDecimal.valueOf(count)));
            }
        }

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
        List<Tier> tiers = tierRepository.findAll();

        Map<String, Long> countsByCode = new HashMap<>();
        long totalActive = 0L;
        for (Object[] row : subscriptionRepository.countActiveSubscriptionsGroupedByTier(now)) {
            String code = (String) row[0];
            long count = ((Number) row[3]).longValue();
            countsByCode.put(code, count);
            totalActive += count;
        }

        List<TierDistributionResponse> result = new ArrayList<>();
        for (Tier tier : tiers) {
            long count = countsByCode.getOrDefault(tier.getCode(), 0L);
            double percentage = totalActive > 0 ? ((double) count / totalActive) * 100.0 : 0.0;

            result.add(TierDistributionResponse.builder()
                    .tierCode(tier.getCode())
                    .tierName(tier.getName())
                    .price(tier.getPrice())
                    .userCount(count)
                    .percentage(Math.round(percentage * 100.0) / 100.0)
                    .build());
        }

        return result;
    }
}
