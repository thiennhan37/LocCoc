package com.loccoc.admin.service;

import com.loccoc.admin.exception.ConflictException;
import com.loccoc.admin.exception.ResourceNotFoundException;
import com.loccoc.admin.model.dto.CreateReportRequest;
import com.loccoc.admin.model.dto.ResolveReportRequest;
import com.loccoc.admin.model.dto.SystemReportResponse;
import com.loccoc.admin.model.entity.SystemReport;
import com.loccoc.admin.repository.SystemReportRepository;
import com.loccoc.admin.security.AdminPrincipal;
import com.loccoc.admin.util.UuidUtils;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;

@Service
@RequiredArgsConstructor
@Slf4j
public class SystemReportService {

    private static final String MODERATION_EVENTS_TOPIC = "admin.moderation.events";

    private final SystemReportRepository reportRepository;
    private final AuditLogService auditLogService;
    private final AdminEventPublisher eventPublisher;

    public Page<SystemReportResponse> getReports(String status, String targetType, Pageable pageable) {
        String normalizedStatus = status != null && !status.isBlank() ? status.trim().toUpperCase(Locale.ROOT) : null;
        String normalizedType = targetType != null && !targetType.isBlank() ? targetType.trim().toUpperCase(Locale.ROOT) : null;

        Page<SystemReport> page;
        if (normalizedStatus != null && normalizedType != null) {
            page = reportRepository.findByStatusAndTargetType(normalizedStatus, normalizedType, pageable);
        } else if (normalizedStatus != null) {
            page = reportRepository.findByStatus(normalizedStatus, pageable);
        } else if (normalizedType != null) {
            page = reportRepository.findByTargetType(normalizedType, pageable);
        } else {
            page = reportRepository.findAll(pageable);
        }
        return page.map(SystemReportResponse::fromEntity);
    }

    public SystemReportResponse getReportById(Long id) {
        return SystemReportResponse.fromEntity(findReportOrThrow(id));
    }

    @Transactional
    public SystemReportResponse createReport(String reporterId, CreateReportRequest request) {
        String normalizedReporterId = UuidUtils.requireUuid(reporterId, "reporterId");
        String normalizedTargetType = request.getTargetType().trim().toUpperCase(Locale.ROOT);
        String normalizedTargetId = "USER".equals(normalizedTargetType)
                ? UuidUtils.requireUuid(request.getTargetId(), "targetId")
                : request.getTargetId().trim();

        SystemReport report = SystemReport.builder()
                .reporterId(normalizedReporterId)
                .targetType(normalizedTargetType)
                .targetId(normalizedTargetId)
                .reason(request.getReason().trim())
                .description(request.getDescription())
                .status("PENDING")
                .build();
        return SystemReportResponse.fromEntity(reportRepository.save(report));
    }

    @Transactional
    public SystemReportResponse resolveReport(
            AdminPrincipal principal,
            Long reportId,
            ResolveReportRequest request,
            String clientIp) {
        SystemReport report = findReportOrThrow(reportId);
        if (!"PENDING".equalsIgnoreCase(report.getStatus())) {
            throw new ConflictException("Report " + reportId + " is already " + report.getStatus());
        }

        report.setStatus(request.getStatus().trim().toUpperCase(Locale.ROOT));
        report.setActionTaken(request.getActionTaken().trim().toUpperCase(Locale.ROOT));
        report.setAdminNote(request.getAdminNote());
        report.setResolvedByAdminId(principal.adminId());

        SystemReport saved = reportRepository.save(report);

        Map<String, Object> auditDetails = new LinkedHashMap<>();
        auditDetails.put("reportId", saved.getId());
        auditDetails.put("targetType", saved.getTargetType());
        auditDetails.put("targetId", saved.getTargetId());
        auditDetails.put("status", saved.getStatus());
        auditDetails.put("actionTaken", saved.getActionTaken());
        auditDetails.put("adminNote", saved.getAdminNote());

        String targetUserIdForAudit = "USER".equalsIgnoreCase(saved.getTargetType()) ? saved.getTargetId() : null;
        auditLogService.logAction(principal.adminId(), "RESOLVE_REPORT", targetUserIdForAudit, auditDetails, clientIp);

        Map<String, Object> eventData = new LinkedHashMap<>();
        eventData.put("reportId", saved.getId());
        eventData.put("targetType", saved.getTargetType());
        eventData.put("targetId", saved.getTargetId());
        eventData.put("status", saved.getStatus());
        eventData.put("actionTaken", saved.getActionTaken());
        eventData.put("adminId", principal.adminId());
        eventPublisher.publish(
                MODERATION_EVENTS_TOPIC,
                saved.getTargetType() + "-" + saved.getTargetId(),
                "ADMIN_MODERATION_ACTION",
                eventData
        );

        return SystemReportResponse.fromEntity(saved);
    }

    private SystemReport findReportOrThrow(Long id) {
        return reportRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Report not found with id: " + id));
    }
}
