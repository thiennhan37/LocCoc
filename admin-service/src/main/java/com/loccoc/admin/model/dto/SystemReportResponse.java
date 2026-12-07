package com.loccoc.admin.model.dto;

import com.loccoc.admin.model.entity.SystemReport;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class SystemReportResponse {
    private Long id;
    private String reporterId;
    private String targetType;
    private String targetId;
    private String reason;
    private String description;
    private String status;
    private String actionTaken;
    private String resolvedByAdminId;
    private String adminNote;
    private LocalDateTime createdAt;
    private LocalDateTime updatedAt;

    public static SystemReportResponse fromEntity(SystemReport report) {
        return SystemReportResponse.builder()
                .id(report.getId())
                .reporterId(report.getReporterId())
                .targetType(report.getTargetType())
                .targetId(report.getTargetId())
                .reason(report.getReason())
                .description(report.getDescription())
                .status(report.getStatus())
                .actionTaken(report.getActionTaken())
                .resolvedByAdminId(report.getResolvedByAdminId())
                .adminNote(report.getAdminNote())
                .createdAt(report.getCreatedAt())
                .updatedAt(report.getUpdatedAt())
                .build();
    }
}
