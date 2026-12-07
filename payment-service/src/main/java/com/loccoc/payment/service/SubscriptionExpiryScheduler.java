package com.loccoc.payment.service;

import lombok.RequiredArgsConstructor;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

@Component
@RequiredArgsConstructor
public class SubscriptionExpiryScheduler {

    private final SubscriptionService subscriptionService;

    @Scheduled(fixedDelayString = "${payment.subscription.expiry-scan-delay-ms:60000}")
    public void expireDueSubscriptions() {
        subscriptionService.expireDueSubscriptions();
    }
}
