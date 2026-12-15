package com.loccoc.admin.service;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.loccoc.admin.model.entity.AdminOutboxEvent;
import com.loccoc.admin.repository.AdminOutboxEventRepository;

import java.time.Instant;
import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;

/**
 * Centralizes safe JSON serialization and standard Kafka Event Envelope publishing.
 */
@Service
@RequiredArgsConstructor
public class AdminEventPublisher {

    private final AdminOutboxEventRepository outboxRepository;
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

    @Transactional
    public void publish(String topic, String key, String eventType, Map<String, Object> data) {
        String eventId = UUID.randomUUID().toString();
        Map<String, Object> envelope = new LinkedHashMap<>();
        envelope.put("eventId", eventId);
        envelope.put("eventType", eventType);
        envelope.put("timestamp", Instant.now().toString());
        envelope.put("version", "1.0");
        envelope.put("data", data);

        AdminOutboxEvent event = new AdminOutboxEvent();
        event.setEventId(eventId);
        event.setTopic(topic);
        event.setEventKey(key);
        event.setPayload(toJson(envelope));
        event.setCreatedAt(LocalDateTime.now());
        event.setAttempts(0);
        outboxRepository.save(event);
    }
}
