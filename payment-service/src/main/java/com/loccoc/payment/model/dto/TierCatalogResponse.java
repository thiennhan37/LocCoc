package com.loccoc.payment.model.dto;

import com.loccoc.payment.model.entity.Tier;

import java.math.BigDecimal;

public record TierCatalogResponse(
        Long id,
        String code,
        String name,
        String description,
        BigDecimal price,
        Integer durationDays,
        String limitsJson,
        String featuresJson
) {
    public static TierCatalogResponse fromEntity(Tier tier) {
        return new TierCatalogResponse(
                tier.getId(),
                tier.getCode(),
                tier.getName(),
                tier.getDescription(),
                tier.getPrice(),
                tier.getDurationDays(),
                tier.getLimitsJson(),
                tier.getFeaturesJson()
        );
    }
}
