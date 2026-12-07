package com.loccoc.admin.model.dto;

import com.loccoc.admin.model.entity.Tier;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.math.BigDecimal;
import java.time.LocalDateTime;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class TierResponse {
    private Long id;
    private String code;
    private String name;
    private String description;
    private BigDecimal price;
    private Integer durationDays;
    private String limitsJson;
    private String featuresJson;
    private Boolean isActive;
    private LocalDateTime createdAt;
    private LocalDateTime updatedAt;

    public static TierResponse fromEntity(Tier tier) {
        return TierResponse.builder()
                .id(tier.getId())
                .code(tier.getCode())
                .name(tier.getName())
                .description(tier.getDescription())
                .price(tier.getPrice())
                .durationDays(tier.getDurationDays())
                .limitsJson(tier.getLimitsJson())
                .featuresJson(tier.getFeaturesJson())
                .isActive(tier.getIsActive())
                .createdAt(tier.getCreatedAt())
                .updatedAt(tier.getUpdatedAt())
                .build();
    }
}
