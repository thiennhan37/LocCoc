package com.loccoc.admin.service;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;

/**
 * Centralizes safe JSON serialization and standard Kafka Event Envelope publishing.
 */
@Service
@RequiredArgsConstructor
@Slf4j
public class AdminEventPublisher {

    private final KafkaTemplate<String, String> kafkaTemplate;
    private final ObjectMapper objectMapper;

    public String toJson(Object value) {
        try {
            return objectMapper.writeValueAsString(value);
        } catch (JsonProcessingException ex) {
            throw new IllegalStateException("Failed to serialize JSON payload", ex);
        }
    }

    public void validateJsonStringIfPresent(String rawJson, String fieldName) {
        if (rawJson == null || rawJson.isBlank()) {
            return;
        }
        try {
            objectMapper.readTree(rawJson);
        } catch (JsonProcessingException ex) {
            throw new IllegalArgumentException(fieldName + " must be valid JSON");
        }
    }

    public void publish(String topic, String key, String eventType, Map<String, Object> data) {
        Map<String, Object> envelope = new LinkedHashMap<>();
        envelope.put("eventId", UUID.randomUUID().toString());
        envelope.put("eventType", eventType);
        envelope.put("timestamp", Instant.now().toString());
        envelope.put("version", "1.0");
        envelope.put("data", data);

        try {
            String payload = objectMapper.writeValueAsString(envelope);
            kafkaTemplate.send(topic, key, payload);
            log.info("Published Kafka event {} to topic {} with key {}", eventType, topic, key);
        } catch (Exception ex) {
            log.warn("Failed to publish Kafka event {} to topic {}: {}", eventType, topic, ex.getMessage());
        }
    }
}
