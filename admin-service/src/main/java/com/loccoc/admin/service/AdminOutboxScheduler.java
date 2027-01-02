package com.loccoc.admin.service;

import com.loccoc.admin.model.entity.AdminOutboxEvent;
import com.loccoc.admin.repository.AdminOutboxEventRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import java.util.List;

@Service
@RequiredArgsConstructor
public class AdminOutboxScheduler {
    private final AdminOutboxEventRepository repository;
    private final AdminOutboxRelay outboxRelay;

    @Scheduled(fixedDelayString = "${admin.outbox.poll-interval-ms:5000}")
    public void relayPendingEvents() {
        List<AdminOutboxEvent> pending = repository.findTop50ByDeliveredAtIsNullOrderByCreatedAtAsc();
        for (AdminOutboxEvent event : pending) {
            outboxRelay.relay(event.getEventId());
        }
    }
}
