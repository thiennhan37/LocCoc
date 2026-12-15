package com.loccoc.admin.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.loccoc.admin.model.entity.AuditLog;
import com.loccoc.admin.repository.AuditLogRepository;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import com.loccoc.admin.repository.AdminOutboxEventRepository;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.verify;

@ExtendWith(MockitoExtension.class)
class AuditLogServiceTest {

    @Mock
    private AuditLogRepository auditLogRepository;
    @Mock
    private AdminOutboxEventRepository outboxRepository;

    @Test
    void serializesDetailsAsValidJsonIncludingSpecialCharacters() throws Exception {
        ObjectMapper mapper = new ObjectMapper();
        AuditLogService service = new AuditLogService(
                auditLogRepository,
                new AdminEventPublisher(outboxRepository, mapper)
        );

        service.logAction(
                "22222222-2222-4222-8222-222222222222",
                "OVERRIDE_USER_TIER",
                "11111111-1111-4111-8111-111111111111",
                Map.of("reason", "quoted \"text\"\nline two"),
                "127.0.0.1"
        );

        ArgumentCaptor<AuditLog> captor = ArgumentCaptor.forClass(AuditLog.class);
        verify(auditLogRepository).save(captor.capture());
        assertThat(mapper.readTree(captor.getValue().getDetailsJson()).path("reason").asText())
                .isEqualTo("quoted \"text\"\nline two");
    }
}
