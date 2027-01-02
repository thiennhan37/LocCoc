package com.loccoc.payment.service;

import com.loccoc.payment.config.PayOSConfig;
import com.loccoc.payment.model.dto.CheckoutResponse;
import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import com.loccoc.payment.repository.TierRepository;
import java.math.BigDecimal;
import java.net.URI;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.concurrent.ThreadLocalRandom;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.server.ResponseStatusException;
import vn.payos.PayOS;
import vn.payos.exception.NotFoundException;
import vn.payos.exception.PayOSException;
import vn.payos.model.v2.paymentRequests.CreatePaymentLinkRequest;
import vn.payos.model.v2.paymentRequests.PaymentLink;
import vn.payos.model.v2.paymentRequests.PaymentLinkItem;
import vn.payos.model.v2.paymentRequests.PaymentLinkStatus;

@Service
@RequiredArgsConstructor
@Slf4j
public class PayOSPaymentService {
    static final String PENDING = "PENDING";
    private static final String HOSTED_PAGE = "pay.payos.vn";

    private final PayOS payOS;
    private final PayOSConfig configuration;
    private final TierRepository tiers;
    private final PaymentTransactionRepository payments;
    private final SubscriptionService subscriptions;
    private final BillingAccountLock accountLock;
    private final TransactionTemplate transactions;

    @Value("${payos.return-url}")
    private String returnUrl;
    @Value("${payos.cancel-url}")
    private String cancelUrl;

    public CheckoutResponse createCheckout(String userId, Long tierId) {
        if (!configuration.isConfigured()) {
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "PayOS chưa được cấu hình.");
        }
        var order = transactions.execute(status -> reserve(userId, tierId));
        if (!tierId.equals(order.getTierId()) || (order.getExpiresAt() != null
                && order.getExpiresAt() <= Instant.now().getEpochSecond())) {
            order = reconcile(order);
            if (!PENDING.equals(order.getStatus())) {
                if (tierId.equals(order.getTierId()) && "SUCCESS".equals(order.getStatus())) return response(order);
                order = transactions.execute(status -> reserve(userId, tierId));
            }
        }
        if (!tierId.equals(order.getTierId())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Bạn đã có một đơn PayOS đang chờ.");
        }
        if (order.getCheckoutUrl() == null) order = createLink(order.getOrderCode());
        return response(order);
    }

    private PaymentTransaction reserve(String userId, Long tierId) {
        accountLock.acquire(userId);
        var pending = payments.findFirstByUserIdAndStatusOrderByIdDesc(userId, PENDING);
        if (pending.isPresent()) return pending.get();

        Tier tier = tiers.findById(tierId).filter(SubscriptionService::isPurchasable)
                .orElseThrow(() -> new IllegalArgumentException("Gói không còn mở bán."));
        if ("GOLD".equals(SubscriptionService.displayCode(tier))
                && subscriptions.getActiveSubscription(userId)
                .filter(active -> "VIP".equals(active.getTier().getCode())).isPresent()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Tài khoản đang có gói VIP.");
        }

        return payments.saveAndFlush(PaymentTransaction.builder()
                .userId(userId)
                .tierId(tierId)
                .amount(tier.getPrice())
                .durationDays(tier.getDurationDays())
                .orderCode(ThreadLocalRandom.current().nextLong(1_000_000_000_000L, 1_000_000_000_000_000L))
                .expiresAt(Instant.now().plusSeconds(1800).getEpochSecond())
                .status(PENDING)
                .build());
    }

    private PaymentTransaction createLink(Long orderCode) {
        try {
            return transactions.execute(status -> {
                var order = payments.lockOrder(orderCode).orElseThrow();
                if (order.getCheckoutUrl() != null || !PENDING.equals(order.getStatus())) return order;
                if (order.getExpiresAt() != null && order.getExpiresAt() <= Instant.now().getEpochSecond()) return order;

                long amount = order.getAmount().longValueExact();
                var request = CreatePaymentLinkRequest.builder()
                        .orderCode(orderCode)
                        .amount(amount)
                        .description(description(order))
                        .returnUrl(returnUrl)
                        .cancelUrl(cancelUrl)
                        .expiredAt(order.getExpiresAt())
                        .items(List.of(PaymentLinkItem.builder().name(description(order)).quantity(1).price(amount).build()))
                        .build();
                var link = payOS.paymentRequests().create(request);
                if (!matches(order, link.getOrderCode(), link.getAmount(), link.getPaymentLinkId())
                        || !isHostedCheckout(link.getCheckoutUrl())) {
                    throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "Không xác minh được liên kết PayOS.");
                }
                order.setPaymentLinkId(link.getPaymentLinkId());
                order.setCheckoutUrl(link.getCheckoutUrl());
                order.setQrCode(link.getQrCode());
                return order;
            });
        } catch (PayOSException error) {
            // The request may have reached PayOS before the connection failed.
            // Recover by the same order code and never create a second payable order.
            log.warn("Could not create PayOS link for order {} ({})", orderCode, error.getClass().getSimpleName());
            return reconcile(payments.findByOrderCode(orderCode).orElseThrow());
        }
    }

    public Optional<CheckoutResponse> current(String userId) {
        return payments.findFirstByUserIdOrderByIdDesc(userId)
                .map(order -> configuration.isConfigured() && PENDING.equals(order.getStatus()) ? reconcile(order) : order)
                .map(this::response);
    }

    private PaymentTransaction reconcile(PaymentTransaction order) {
        final PaymentLink link;
        try {
            link = payOS.paymentRequests().get(order.getOrderCode());
        } catch (NotFoundException error) {
            if (order.getCheckoutUrl() == null && order.getExpiresAt() != null
                    && order.getExpiresAt() <= Instant.now().getEpochSecond()) {
                setTerminalStatus(order.getOrderCode(), "EXPIRED");
            }
            return payments.findByOrderCode(order.getOrderCode()).orElseThrow();
        } catch (PayOSException error) {
            log.warn("Could not check PayOS order {} ({})", order.getOrderCode(), error.getClass().getSimpleName());
            return order;
        }
        if (!matches(order, link.getOrderCode(), link.getAmount(), link.getId())) return order;

        if (link.getStatus() == PaymentLinkStatus.PAID && link.getAmountPaid() != null
                && link.getAmountPaid().equals(link.getAmount()) && Long.valueOf(0).equals(link.getAmountRemaining())) {
            subscriptions.processSuccessfulPayment(order.getOrderCode(), link.getAmountPaid(), link.getId(), null);
        } else if (link.getStatus() == PaymentLinkStatus.CANCELLED || link.getStatus() == PaymentLinkStatus.EXPIRED
                || link.getStatus() == PaymentLinkStatus.FAILED) {
            setTerminalStatus(order.getOrderCode(), link.getStatus().name());
        } else if (order.getCheckoutUrl() == null) {
            transactions.executeWithoutResult(status -> payments.lockOrder(order.getOrderCode()).ifPresent(locked -> {
                if (PENDING.equals(locked.getStatus()) && locked.getCheckoutUrl() == null) {
                    locked.setPaymentLinkId(link.getId());
                    locked.setCheckoutUrl("https://" + HOSTED_PAGE + "/web/" + link.getId());
                }
            }));
        }
        return payments.findByOrderCode(order.getOrderCode()).orElseThrow();
    }

    private void setTerminalStatus(Long orderCode, String result) {
        transactions.executeWithoutResult(status -> payments.lockOrder(orderCode).ifPresent(order -> {
            if (PENDING.equals(order.getStatus())) order.setStatus(result);
        }));
    }

    private boolean matches(PaymentTransaction order, Long orderCode, Long amount, String linkId) {
        return order.getOrderCode().equals(orderCode) && amount != null
                && order.getAmount().compareTo(BigDecimal.valueOf(amount)) == 0
                && linkId != null && linkId.matches("[A-Za-z0-9-]{8,100}")
                && (order.getPaymentLinkId() == null || order.getPaymentLinkId().equals(linkId));
    }

    private boolean isHostedCheckout(String value) {
        if (value == null) return false;
        try {
            var url = URI.create(value);
            return "https".equalsIgnoreCase(url.getScheme()) && HOSTED_PAGE.equalsIgnoreCase(url.getHost())
                    && url.getUserInfo() == null && (url.getPort() == -1 || url.getPort() == 443);
        } catch (IllegalArgumentException error) {
            return false;
        }
    }

    private String description(PaymentTransaction order) {
        return "LOCCOC " + tierCode(order);
    }

    private String tierCode(PaymentTransaction order) {
        return tiers.findById(order.getTierId()).map(SubscriptionService::displayCode).orElse("");
    }

    private CheckoutResponse response(PaymentTransaction order) {
        return CheckoutResponse.builder()
                .orderCode(order.getOrderCode())
                .amount(order.getAmount().longValueExact())
                .description(description(order))
                .tierCode(tierCode(order))
                .status(order.getStatus())
                .checkoutUrl(PENDING.equals(order.getStatus()) ? order.getCheckoutUrl() : null)
                .qrCode(PENDING.equals(order.getStatus()) ? order.getQrCode() : null)
                .build();
    }
}
