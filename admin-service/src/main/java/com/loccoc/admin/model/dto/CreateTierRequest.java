package com.loccoc.admin.model.dto;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.Data;

import java.math.BigDecimal;

@Data
public class CreateTierRequest {

    @NotBlank(message = "Tier code is required")
    @Pattern(regexp = "^[A-Za-z0-9_-]{2,50}$", message = "Tier code must be 2-50 alphanumeric, '-' or '_' characters")
    private String code;

    @NotBlank(message = "Tier name is required")
    @Size(max = 100, message = "Tier name must not exceed 100 characters")
    private String name;

    private String description;

    @NotNull(message = "Price is required")
    @DecimalMin(value = "0.0", inclusive = true, message = "Price must be >= 0")
    private BigDecimal price;

    @NotNull(message = "Duration in days is required")
    @Min(value = 1, message = "Duration must be at least 1 day")
    private Integer durationDays;

    private String limitsJson;
    private String featuresJson;

    public void setCode(String code) {
        this.code = code == null ? null : code.trim();
    }
}
