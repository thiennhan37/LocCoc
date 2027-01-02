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
public class ResolveReportRequest {

    @NotBlank(message = "Status is required (RESOLVED, REJECTED)")
    @Pattern(regexp = "^(?i)(RESOLVED|REJECTED)$", message = "Status must be RESOLVED or REJECTED")
    private String status;

    @NotBlank(message = "Action taken is required (BAN_USER, DELETE_POST, DISMISS, WARNING)")
    @Pattern(regexp = "^(?i)(BAN_USER|DELETE_POST|DISMISS|WARNING)$", message = "Action taken must be BAN_USER, DELETE_POST, DISMISS, or WARNING")
    private String actionTaken;

    @Size(max = 500, message = "Admin note must not exceed 500 characters")
    private String adminNote;
}
