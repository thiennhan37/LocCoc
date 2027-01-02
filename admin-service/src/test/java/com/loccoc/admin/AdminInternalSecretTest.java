package com.loccoc.admin;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@TestPropertySource(properties = "admin.security.internal-gateway-secret=super-secret-token")
class AdminInternalSecretTest {

    private static final String ADMIN_ID = "11111111-1111-4111-8111-111111111111";

    @Autowired
    private MockMvc mockMvc;

    @MockitoBean
    private StringRedisTemplate redisTemplate;

    @MockitoBean
    private KafkaTemplate<String, String> kafkaTemplate;

    @Test
    void rejectsMissingOrWrongInternalSecretAndAllowsValidSecret() throws Exception {
        mockMvc.perform(get("/admin/tiers")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin"))
                .andExpect(status().isUnauthorized());

        mockMvc.perform(get("/admin/tiers")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .header("x-internal-gateway-secret", "wrong-secret"))
                .andExpect(status().isUnauthorized());

        mockMvc.perform(get("/admin/tiers")
                        .header("x-user-id", ADMIN_ID)
                        .header("x-user-role", "admin")
                        .header("x-internal-gateway-secret", "super-secret-token"))
                .andExpect(status().isOk());
    }
}
