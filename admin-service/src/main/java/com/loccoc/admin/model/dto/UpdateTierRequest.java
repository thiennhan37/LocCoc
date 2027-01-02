package com.loccoc.admin.model.dto;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.Data;

import java.math.BigDecimal;

@Data
public class UpdateTierRequest {

    @Size(max = 100, message = "Tier name must not exceed 100 characters")
    @Pattern(regexp = ".*\\S.*", message = "Tier name must not be blank")
    private String name;

    private String description;

    @DecimalMin(value = "0.0", inclusive = true, message = "Price must be >= 0")
    private BigDecimal price;

    @Min(value = 1, message = "Duration must be at least 1 day")
    private Integer durationDays;

    private String limitsJson;
    private String featuresJson;
    private Boolean isActive;
}
