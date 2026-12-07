package com.loccoc.admin.model.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class CreateReportRequest {

    @NotBlank(message = "Reporter ID is required")
    @Size(max = 36, message = "Reporter ID must not exceed 36 characters")
    private String reporterId;

    @NotBlank(message = "Target type is required (USER, POST, COMMENT, CHAT)")
    @Pattern(regexp = "^(?i)(USER|POST|COMMENT|CHAT)$", message = "Target type must be USER, POST, COMMENT, or CHAT")
    private String targetType;

    @NotBlank(message = "Target ID is required")
    @Size(max = 64, message = "Target ID must not exceed 64 characters")
    private String targetId;

    @NotBlank(message = "Reason is required")
    @Size(max = 255, message = "Reason must not exceed 255 characters")
    private String reason;

    private String description;
}
