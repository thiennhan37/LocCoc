package com.loccoc.payment.model.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import lombok.Data;

@Data
public class CreateCheckoutRequest {
    @NotNull(message = "Tier ID is required")
    @Positive(message = "Tier ID must be positive")
    private Long tierId;
}
