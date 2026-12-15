package com.loccoc.admin.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.admin.exception.ConflictException;
import com.loccoc.admin.model.dto.CreateReportRequest;
import com.loccoc.admin.model.dto.ResolveReportRequest;
import com.loccoc.admin.model.entity.AuditLog;
import com.loccoc.admin.model.entity.SystemReport;
import com.loccoc.admin.repository.AuditLogRepository;
import com.loccoc.admin.repository.SystemReportRepository;
import com.loccoc.admin.security.AdminPrincipal;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import com.loccoc.admin.model.entity.AdminOutboxEvent;
import com.loccoc.admin.repository.AdminOutboxEventRepository;

import java.util.Map;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class SystemReportServiceTest {

    private static final String USER_ID = "11111111-1111-4111-8111-111111111111";
    private static final String ADMIN_ID = "22222222-2222-4222-8222-222222222222";

    @Mock
    private SystemReportRepository reportRepository;
    @Mock
    private AuditLogRepository auditLogRepository;
    @Mock
    private AdminOutboxEventRepository outboxRepository;

    private ObjectMapper objectMapper;
    private SystemReportService service;

    @BeforeEach
    void setUp() {
        objectMapper = new ObjectMapper();
        AdminEventPublisher eventPublisher = new AdminEventPublisher(outboxRepository, objectMapper);
        AuditLogService auditLogService = new AuditLogService(auditLogRepository, eventPublisher);
        service = new SystemReportService(reportRepository, auditLogService, eventPublisher);
    }

    @Test
    void createsReportUsingAuthenticatedReporterIdInsteadOfBodyIdentity() {
        CreateReportRequest request = CreateReportRequest.builder()
                .targetType("user")
                .targetId(USER_ID)
                .reason("Abuse")
                .description("A report")
                .build();
        when(reportRepository.save(any(SystemReport.class))).thenAnswer(invocation -> {
            SystemReport report = invocation.getArgument(0);
            report.setId(5L);
            return report;
        });

        var response = service.createReport(USER_ID, request);

        assertThat(response.getReporterId()).isEqualTo(USER_ID);
        assertThat(response.getStatus()).isEqualTo("PENDING");
        ArgumentCaptor<SystemReport> captor = ArgumentCaptor.forClass(SystemReport.class);
        verify(reportRepository).save(captor.capture());
        assertThat(captor.getValue().getTargetType()).isEqualTo("USER");
        assertThat(captor.getValue().getTargetId()).isEqualTo(USER_ID);
    }

    @Test
    void resolvesUserReportAndSerializesAuditDetailsAsJson() throws Exception {
        SystemReport report = pendingReport("USER", USER_ID);
        when(reportRepository.findById(5L)).thenReturn(Optional.of(report));
        when(reportRepository.save(any(SystemReport.class))).thenAnswer(invocation -> invocation.getArgument(0));
        ResolveReportRequest request = ResolveReportRequest.builder()
                .status("resolved")
                .actionTaken("ban_user")
                .adminNote("Quote: \"reviewed\"; path C:\\temp\\file\nApproved")
                .build();

        service.resolveReport(
                new AdminPrincipal(ADMIN_ID, "admin", "127.0.0.1"),
                5L,
                request,
                "203.0.113.9"
        );

        ArgumentCaptor<AuditLog> auditCaptor = ArgumentCaptor.forClass(AuditLog.class);
        verify(auditLogRepository).save(auditCaptor.capture());
        AuditLog audit = auditCaptor.getValue();
        assertThat(audit.getTargetUserId()).isEqualTo(USER_ID);
        Map<?, ?> details = objectMapper.readValue(audit.getDetailsJson(), Map.class);
        assertThat(details.get("targetType")).isEqualTo("USER");
        assertThat(details.get("targetId")).isEqualTo(USER_ID);
        assertThat(details.get("adminNote")).isEqualTo("Quote: \"reviewed\"; path C:\\temp\\file\nApproved");
        assertThat(audit.getIpAddress()).isEqualTo("203.0.113.9");
        ArgumentCaptor<AdminOutboxEvent> eventCaptor = ArgumentCaptor.forClass(AdminOutboxEvent.class);
        verify(outboxRepository, org.mockito.Mockito.atLeastOnce()).save(eventCaptor.capture());
        assertThat(eventCaptor.getAllValues()).anySatisfy(event -> {
            assertThat(event.getTopic()).isEqualTo("admin.moderation.events");
            assertThat(event.getEventKey()).isEqualTo("USER-" + USER_ID);
        });
    }

    @Test
    void doesNotStoreNonUserTargetIdInAuditTargetUserColumn() throws Exception {
        SystemReport report = pendingReport("POST", "post:123");
        when(reportRepository.findById(5L)).thenReturn(Optional.of(report));
        when(reportRepository.save(any(SystemReport.class))).thenAnswer(invocation -> invocation.getArgument(0));

        service.resolveReport(
                new AdminPrincipal(ADMIN_ID, "admin", "127.0.0.1"),
                5L,
                ResolveReportRequest.builder().status("REJECTED").actionTaken("DISMISS").build(),
                "127.0.0.1"
        );

        ArgumentCaptor<AuditLog> auditCaptor = ArgumentCaptor.forClass(AuditLog.class);
        verify(auditLogRepository).save(auditCaptor.capture());
        assertThat(auditCaptor.getValue().getTargetUserId()).isNull();
        Map<?, ?> details = objectMapper.readValue(auditCaptor.getValue().getDetailsJson(), Map.class);
        assertThat(details.get("targetType")).isEqualTo("POST");
        assertThat(details.get("targetId")).isEqualTo("post:123");
    }

    @ParameterizedTest
    @ValueSource(strings = {"RESOLVED", "REJECTED"})
    void preventsResolvingAReportMoreThanOnce(String terminalStatus) {
        SystemReport report = pendingReport("POST", "post:123");
        report.setStatus(terminalStatus);
        when(reportRepository.findById(5L)).thenReturn(Optional.of(report));

        assertThatThrownBy(() -> service.resolveReport(
                new AdminPrincipal(ADMIN_ID, "admin", "127.0.0.1"),
                5L,
                ResolveReportRequest.builder().status("REJECTED").actionTaken("DISMISS").build(),
                "127.0.0.1"
        )).isInstanceOf(ConflictException.class);

        verify(reportRepository, never()).save(any(SystemReport.class));
        verify(auditLogRepository, never()).save(any(AuditLog.class));
        verifyNoInteractions(outboxRepository);
    }

    private SystemReport pendingReport(String targetType, String targetId) {
        return SystemReport.builder()
                .id(5L)
                .reporterId(USER_ID)
                .targetType(targetType)
                .targetId(targetId)
                .reason("Abuse")
                .status("PENDING")
                .build();
    }
}
