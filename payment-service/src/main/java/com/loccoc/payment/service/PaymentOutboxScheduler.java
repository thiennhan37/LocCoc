package com.loccoc.payment.service;

import com.loccoc.payment.model.entity.PaymentOutboxEvent;
import com.loccoc.payment.repository.PaymentOutboxEventRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import java.util.List;

@Service
@RequiredArgsConstructor
public class PaymentOutboxScheduler {
    private final PaymentOutboxEventRepository repository;
    private final PaymentOutboxRelay outboxRelay;

    @Scheduled(fixedDelayString = "${payment.outbox.poll-interval-ms:5000}")
    public void relayPendingEvents() {
        List<PaymentOutboxEvent> pending = repository.findTop50ByDeliveredAtIsNullOrderByCreatedAtAsc();
        for (PaymentOutboxEvent event : pending) {
            outboxRelay.relay(event.getEventId());
        }
    }
}
