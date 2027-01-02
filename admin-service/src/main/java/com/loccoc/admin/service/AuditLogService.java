package com.loccoc.admin.service;

import com.loccoc.admin.model.dto.AuditLogResponse;
import com.loccoc.admin.model.entity.AuditLog;
import com.loccoc.admin.repository.AuditLogRepository;
import com.loccoc.admin.util.UuidUtils;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;

import java.util.Locale;
import java.util.Map;

@Service
@RequiredArgsConstructor
@Slf4j
public class AuditLogService {

    private final AuditLogRepository auditLogRepository;
    private final AdminEventPublisher eventPublisher;

    public void logAction(String adminId, String action, String targetUserId, Map<String, Object> details, String ipAddress) {
        String detailsJson = details != null ? eventPublisher.toJson(details) : null;
        AuditLog logEntry = AuditLog.builder()
                .adminId(adminId)
                .action(action)
                .targetUserId(targetUserId)
                .detailsJson(detailsJson)
                .ipAddress(ipAddress)
                .build();
        auditLogRepository.save(logEntry);
        log.info("AUDIT: Admin {} executed {} on target user {}", adminId, action, targetUserId);
    }

    public Page<AuditLogResponse> getLogsByAdmin(String adminId, Pageable pageable) {
        String normalizedAdminId = UuidUtils.requireUuid(adminId, "adminId");
        return auditLogRepository.findByAdminId(normalizedAdminId, pageable)
                .map(AuditLogResponse::fromEntity);
    }

    public Page<AuditLogResponse> getLogsByTargetUser(String targetUserId, Pageable pageable) {
        String normalizedTargetUserId = UuidUtils.requireUuid(targetUserId, "targetUserId");
        return auditLogRepository.findByTargetUserId(normalizedTargetUserId, pageable)
                .map(AuditLogResponse::fromEntity);
    }

    public Page<AuditLogResponse> getAllLogs(String action, Pageable pageable) {
        Page<AuditLog> page = (action != null && !action.isBlank())
                ? auditLogRepository.findByAction(action.trim().toUpperCase(Locale.ROOT), pageable)
                : auditLogRepository.findAll(pageable);
        return page.map(AuditLogResponse::fromEntity);
    }
}
