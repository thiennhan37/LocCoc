package com.loccoc.admin.controller;

import com.loccoc.admin.exception.GlobalExceptionHandler;
import com.loccoc.admin.model.dto.AuditLogResponse;
import com.loccoc.admin.security.AdminAuthInterceptor;
import com.loccoc.admin.security.AdminPrincipalArgumentResolver;
import com.loccoc.admin.security.AdminSecurityProperties;
import com.loccoc.admin.service.AuditLogService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.util.List;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@ExtendWith(MockitoExtension.class)
class AuditLogControllerTest {

    private static final String ADMIN_ID = "22222222-2222-4222-8222-222222222222";

    @Mock
    private AuditLogService auditLogService;

    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.standaloneSetup(new AuditLogController(auditLogService))
                .addInterceptors(new AdminAuthInterceptor(new AdminSecurityProperties()))
                .setCustomArgumentResolvers(new AdminPrincipalArgumentResolver())
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    @Test
    void providesAdminSpecificAuditLogRoute() throws Exception {
        Page<AuditLogResponse> page = new PageImpl<>(List.of(), PageRequest.of(0, 20), 0);
        when(auditLogService.getLogsByAdmin(eq(ADMIN_ID), any())).thenReturn(page);

        mockMvc.perform(get("/admin/audit-logs/admin/{adminId}", ADMIN_ID)
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.data.totalElements").value(0));

        verify(auditLogService).getLogsByAdmin(eq(ADMIN_ID), any());
    }
}
