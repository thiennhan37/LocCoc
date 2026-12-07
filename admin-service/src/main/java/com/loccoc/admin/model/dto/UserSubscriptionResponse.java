package com.loccoc.admin.model.dto;

import com.loccoc.admin.model.entity.UserSubscription;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class UserSubscriptionResponse {
    private Long id;
    private String userId;
    private TierResponse tier;
    private String status;
    private LocalDateTime startDate;
    private LocalDateTime endDate;
    private Boolean autoRenew;
    private String updatedByAdminId;
    private LocalDateTime createdAt;
    private LocalDateTime updatedAt;

    public static UserSubscriptionResponse fromEntity(UserSubscription sub) {
        return UserSubscriptionResponse.builder()
                .id(sub.getId())
                .userId(sub.getUserId())
                .tier(sub.getTier() != null ? TierResponse.fromEntity(sub.getTier()) : null)
                .status(sub.getStatus())
                .startDate(sub.getStartDate())
                .endDate(sub.getEndDate())
                .autoRenew(sub.getAutoRenew())
                .updatedByAdminId(sub.getUpdatedByAdminId())
                .createdAt(sub.getCreatedAt())
                .updatedAt(sub.getUpdatedAt())
                .build();
    }
}
