package com.loccoc.payment.service;

import com.loccoc.payment.model.entity.PaymentOutboxEvent;
import com.loccoc.payment.repository.PaymentOutboxEventRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import java.time.LocalDateTime;
import java.util.List;
import java.util.concurrent.TimeUnit;

@Service
@RequiredArgsConstructor
@Slf4j
public class PaymentOutboxRelay {
    private final PaymentOutboxEventRepository repository;
    private final KafkaTemplate<String, String> kafkaTemplate;

    @Scheduled(fixedDelayString = "${payment.outbox.poll-interval-ms:5000}")
    public void relayPendingEvents() {
        List<PaymentOutboxEvent> pending = repository.findTop50ByDeliveredAtIsNullOrderByCreatedAtAsc();
        for (PaymentOutboxEvent event : pending) relay(event.getEventId());
    }

    @Transactional
    public void relay(String eventId) {
        PaymentOutboxEvent event = repository.findByIdForUpdate(eventId).orElse(null);
        if (event == null || event.getDeliveredAt() != null) return;
        try {
            kafkaTemplate.send(event.getTopic(), event.getEventKey(), event.getPayload())
                    .get(10, TimeUnit.SECONDS);
            event.setDeliveredAt(LocalDateTime.now());
        } catch (Exception ex) {
            event.setAttempts(event.getAttempts() + 1);
            log.warn("Kafka outbox delivery failed for event {} (attempt {})", eventId, event.getAttempts());
        }
        repository.save(event);
    }
}

