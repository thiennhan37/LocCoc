package com.loccoc.payment.service;

import com.loccoc.payment.model.entity.PaymentOutboxEvent;
import com.loccoc.payment.repository.PaymentOutboxEventRepository;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class PaymentOutboxSchedulerTest {

    @Test
    void delegatesEachPendingEventToTransactionalRelayBean() {
        PaymentOutboxEventRepository repository = mock(PaymentOutboxEventRepository.class);
        PaymentOutboxRelay relay = mock(PaymentOutboxRelay.class);
        PaymentOutboxEvent first = new PaymentOutboxEvent();
        first.setEventId("event-1");
        PaymentOutboxEvent second = new PaymentOutboxEvent();
        second.setEventId("event-2");
        when(repository.findTop50ByDeliveredAtIsNullOrderByCreatedAtAsc())
                .thenReturn(List.of(first, second));

        new PaymentOutboxScheduler(repository, relay).relayPendingEvents();

        verify(relay).relay("event-1");
        verify(relay).relay("event-2");
    }
}
