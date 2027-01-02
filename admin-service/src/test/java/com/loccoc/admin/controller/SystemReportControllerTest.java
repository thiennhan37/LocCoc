package com.loccoc.admin.controller;

import com.loccoc.admin.exception.GlobalExceptionHandler;
import com.loccoc.admin.exception.ConflictException;
import com.loccoc.admin.model.dto.SystemReportResponse;
import com.loccoc.admin.security.AdminAuthInterceptor;
import com.loccoc.admin.security.AdminPrincipalArgumentResolver;
import com.loccoc.admin.security.AdminSecurityProperties;
import com.loccoc.admin.service.SystemReportService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.mockito.Mockito.never;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@ExtendWith(MockitoExtension.class)
class SystemReportControllerTest {

    private static final String ADMIN_ID = "22222222-2222-4222-8222-222222222222";

    @Mock
    private SystemReportService reportService;

    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.standaloneSetup(new SystemReportController(reportService))
                .addInterceptors(new AdminAuthInterceptor(new AdminSecurityProperties()))
                .setCustomArgumentResolvers(new AdminPrincipalArgumentResolver())
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    @Test
    void passesFirstForwardedClientAddressToReportAudit() throws Exception {
        SystemReportResponse response = SystemReportResponse.builder()
                .id(7L)
                .status("RESOLVED")
                .build();
        when(reportService.resolveReport(any(), eq(7L), any(), eq("203.0.113.9")))
                .thenReturn(response);

        mockMvc.perform(put("/admin/reports/7/resolve")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .header("X-Forwarded-For", "203.0.113.9, 10.0.0.1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"status":"RESOLVED","actionTaken":"DISMISS"}
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.status").value("RESOLVED"));

        verify(reportService).resolveReport(any(), eq(7L), any(), eq("203.0.113.9"));
    }

    @Test
    void returnsConflictWhenAdminAttemptsToResolveAnAlreadyResolvedReport() throws Exception {
        when(reportService.resolveReport(any(), eq(7L), any(), any()))
                .thenThrow(new ConflictException("Report 7 is already RESOLVED"));

        mockMvc.perform(put("/admin/reports/7/resolve")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"status":"REJECTED","actionTaken":"DISMISS"}
                                """))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.statusCode").value(409));
    }

    @Test
    void deniesNonAdminFromResolvingAReport() throws Exception {
        mockMvc.perform(put("/admin/reports/7/resolve")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "user")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"status":"RESOLVED","actionTaken":"DISMISS"}
                                """))
                .andExpect(status().isForbidden());

        verify(reportService, never()).resolveReport(any(), any(), any(), any());
    }
}
