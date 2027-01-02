package com.loccoc.admin.controller;

import com.loccoc.admin.exception.GlobalExceptionHandler;
import com.loccoc.admin.model.dto.SystemReportResponse;
import com.loccoc.admin.service.SystemReportService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@ExtendWith(MockitoExtension.class)
class UserReportControllerTest {

    private static final String USER_ID = "11111111-1111-4111-8111-111111111111";

    @Mock
    private SystemReportService reportService;

    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.standaloneSetup(new UserReportController(reportService))
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    @Test
    void createsReportOutsideAdminRouteUsingGatewayUserIdentity() throws Exception {
        SystemReportResponse response = SystemReportResponse.builder()
                .id(7L)
                .reporterId(USER_ID)
                .targetType("USER")
                .targetId("22222222-2222-4222-8222-222222222222")
                .status("PENDING")
                .build();
        when(reportService.createReport(eq(USER_ID), any())).thenReturn(response);

        mockMvc.perform(post("/reports")
                        .header("x-user-id", USER_ID)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "targetType": "USER",
                                  "targetId": "22222222-2222-4222-8222-222222222222",
                                  "reason": "Abuse"
                                }
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.statusCode").value(200))
                .andExpect(jsonPath("$.data.reporterId").value(USER_ID))
                .andExpect(jsonPath("$.data.status").value("PENDING"));

        ArgumentCaptor<com.loccoc.admin.model.dto.CreateReportRequest> request =
                ArgumentCaptor.forClass(com.loccoc.admin.model.dto.CreateReportRequest.class);
        verify(reportService).createReport(eq(USER_ID), request.capture());
        assertThat(request.getValue().getTargetType()).isEqualTo("USER");
    }

    @Test
    void rejectsMissingGatewayIdentityWithUnauthorized() throws Exception {
        mockMvc.perform(post("/reports")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "targetType": "POST",
                                  "targetId": "post-123",
                                  "reason": "Abuse"
                                }
                                """))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.statusCode").value(401));
    }

    @Test
    void rejectsMalformedGatewayIdentityWithUnauthorized() throws Exception {
        mockMvc.perform(post("/reports")
                        .header("x-user-id", "1-1-1-1-1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "targetType": "POST",
                                  "targetId": "post-123",
                                  "reason": "Abuse"
                                }
                                """))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.statusCode").value(401));
    }

    @Test
    void ignoresReporterIdInRequestBodyAndUsesGatewayIdentity() throws Exception {
        SystemReportResponse response = SystemReportResponse.builder()
                .id(8L)
                .reporterId(USER_ID)
                .targetType("POST")
                .targetId("post-123")
                .status("PENDING")
                .build();
        when(reportService.createReport(eq(USER_ID), any())).thenReturn(response);

        mockMvc.perform(post("/reports")
                        .header("x-user-id", USER_ID)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "reporterId": "22222222-2222-4222-8222-222222222222",
                                  "targetType": "POST",
                                  "targetId": "post-123",
                                  "reason": "Abuse"
                                }
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.data.reporterId").value(USER_ID));

        verify(reportService).createReport(eq(USER_ID), any());
    }
}
