package com.loccoc.payment.service;

import com.loccoc.payment.PaymentServiceApplication;
import org.junit.jupiter.api.Test;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.Scheduled;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;

class SubscriptionExpirySchedulerTest {

    @Test
    void scheduledTriggerDelegatesToExpiryService() throws Exception {
        SubscriptionService subscriptionService = mock(SubscriptionService.class);
        SubscriptionExpiryScheduler scheduler = new SubscriptionExpiryScheduler(subscriptionService);

        scheduler.expireDueSubscriptions();

        verify(subscriptionService).expireDueSubscriptions();
        assertThat(SubscriptionExpiryScheduler.class
                .getMethod("expireDueSubscriptions")
                .getAnnotation(Scheduled.class)).isNotNull();
        assertThat(PaymentServiceApplication.class.getAnnotation(EnableScheduling.class)).isNotNull();
    }
}
