package com.loccoc.admin.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.kafka.core.KafkaTemplate;

import java.util.LinkedHashMap;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;

class AdminEventPublisherTest {

    @Test
    @SuppressWarnings("unchecked")
    void serializesKafkaEnvelopeWithObjectMapper() throws Exception {
        KafkaTemplate<String, String> kafkaTemplate = mock(KafkaTemplate.class);
        ObjectMapper objectMapper = new ObjectMapper();
        AdminEventPublisher publisher = new AdminEventPublisher(kafkaTemplate, objectMapper);
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("id", 42L);
        data.put("code", "PRO");

        publisher.publish("tier.events", "tier-PRO", "TIER_UPDATED", data);

        ArgumentCaptor<String> payload = ArgumentCaptor.forClass(String.class);
        verify(kafkaTemplate).send(eq("tier.events"), eq("tier-PRO"), payload.capture());
        JsonNode envelope = objectMapper.readTree(payload.getValue());
        assertThat(envelope.path("eventId").asText()).matches(
                "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$");
        assertThat(envelope.path("eventType").asText()).isEqualTo("TIER_UPDATED");
        assertThat(envelope.path("data").path("id").asLong()).isEqualTo(42L);
        assertThat(envelope.path("data").path("code").asText()).isEqualTo("PRO");
    }
}
