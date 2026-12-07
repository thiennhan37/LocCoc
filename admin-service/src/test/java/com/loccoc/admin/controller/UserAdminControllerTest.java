package com.loccoc.admin.controller;

import com.loccoc.admin.exception.GlobalExceptionHandler;
import com.loccoc.admin.model.dto.UserAdminQuery;
import com.loccoc.admin.model.dto.UserAdminResponse;
import com.loccoc.admin.security.AdminAuthInterceptor;
import com.loccoc.admin.security.AdminPrincipalArgumentResolver;
import com.loccoc.admin.security.AdminSecurityProperties;
import com.loccoc.admin.service.UserAdminService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@ExtendWith(MockitoExtension.class)
class UserAdminControllerTest {

    @Mock
    private UserAdminService userAdminService;

    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        UserAdminController controller = new UserAdminController(userAdminService);
        mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .addInterceptors(new AdminAuthInterceptor(new AdminSecurityProperties()))
                .setCustomArgumentResolvers(new AdminPrincipalArgumentResolver())
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    @Test
    void returnsEnvelopeWithPagedUserProjection() throws Exception {
        UserAdminResponse response = UserAdminResponse.builder()
                .id("11111111-1111-4111-8111-111111111111")
                .email("user@example.com")
                .status("ACTIVE")
                .role("USER")
                .build();
        when(userAdminService.listUsers(any(UserAdminQuery.class), eq("Bearer token")))
                .thenReturn(new PageImpl<>(List.of(response), PageRequest.of(0, 20), 1));

        mockMvc.perform(get("/admin/users")
                        .header("Authorization", "Bearer token")
                        .header("x-user-id", "22222222-2222-4222-8222-222222222222")
                        .header("x-user-role", "admin"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.statusCode").value(200))
                .andExpect(jsonPath("$.data.totalElements").value(1))
                .andExpect(jsonPath("$.data.content[0].id").value(response.getId()))
                .andExpect(jsonPath("$.data.content[0].status").value("ACTIVE"));

        ArgumentCaptor<UserAdminQuery> query = ArgumentCaptor.forClass(UserAdminQuery.class);
        verify(userAdminService).listUsers(query.capture(), eq("Bearer token"));
        assertThat(query.getValue().getPage()).isZero();
        assertThat(query.getValue().getSize()).isEqualTo(20);
    }

    @Test
    void rejectsPageSizesAboveTheDocumentedMaximum() throws Exception {
        mockMvc.perform(get("/admin/users")
                        .param("size", "101")
                        .header("Authorization", "Bearer token")
                        .header("x-user-id", "22222222-2222-4222-8222-222222222222")
                        .header("x-user-role", "admin"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.statusCode").value(400));
    }
}
