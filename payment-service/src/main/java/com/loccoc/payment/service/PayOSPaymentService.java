package com.loccoc.payment.service;

import com.loccoc.payment.model.dto.CheckoutResponse;
import com.loccoc.payment.model.dto.PaymentTransactionResponse;
import com.loccoc.payment.model.dto.TierCatalogResponse;
import com.loccoc.payment.model.entity.PaymentCheckoutAttempt;
import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.exception.ConflictException;
import com.loccoc.payment.exception.PaymentProviderException;
import com.loccoc.payment.repository.PaymentCheckoutAttemptRepository;
import com.loccoc.payment.repository.PaymentCheckoutUserLockRepository;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import com.loccoc.payment.repository.TierRepository;
import com.loccoc.payment.security.PaymentSecurity;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import vn.payos.PayOS;
import vn.payos.model.v2.paymentRequests.CreatePaymentLinkRequest;
import vn.payos.model.v2.paymentRequests.CreatePaymentLinkResponse;
import vn.payos.model.v2.paymentRequests.PaymentLinkItem;
import vn.payos.model.v2.paymentRequests.PaymentLink;
import vn.payos.model.v2.paymentRequests.PaymentLinkStatus;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Optional;

@Service
@RequiredArgsConstructor
@Slf4j
public class PayOSPaymentService {

    private final PayOS payOS;
    private final TierRepository tierRepository;
    private final PaymentTransactionRepository paymentRepo;
    private final PaymentCheckoutAttemptRepository checkoutAttemptRepo;
    private final PaymentCheckoutUserLockRepository checkoutUserLockRepository;
    private final OrderCodeGenerator orderCodeGenerator;
    private final PaymentTransactionWriter transactionWriter;
    private final SubscriptionService subscriptionService;

    @Value("${payos.return-url:http://localhost:8080/payments/success}")
    private String returnUrl;

    @Value("${payos.cancel-url:http://localhost:8080/payments/cancel}")
    private String cancelUrl;

    @Value("${payment.checkout.expiration-minutes:15}")
    private long checkoutExpirationMinutes = 15;

    @Transactional
    public CheckoutResponse createCheckout(String userId, Long tierId, String idempotencyKey) {
        if (checkoutExpirationMinutes <= 0) {
            throw new IllegalStateException("Payment checkout expiration must be positive");
        }
        String canonicalUserId = PaymentSecurity.requireCanonicalUserId(userId);
        String normalizedIdempotencyKey = validateIdempotencyKey(idempotencyKey);
        Tier tier = tierRepository.findById(tierId)
                .orElseThrow(() -> new IllegalArgumentException("Tier not found with ID: " + tierId));

        if (!Boolean.TRUE.equals(tier.getIsActive())) {
            throw new IllegalArgumentException("Selected tier is not active");
        }
        if (tier.getPrice() == null || tier.getPrice().signum() <= 0) {
            throw new IllegalArgumentException("Selected tier must have a price greater than zero");
        }

        long amount;
        try {
            amount = tier.getPrice().setScale(0, RoundingMode.UNNECESSARY).longValueExact();
        } catch (ArithmeticException ex) {
            throw new IllegalArgumentException("Tier price must be an exact VND amount", ex);
        }
        checkoutUserLockRepository.lockUser(canonicalUserId);

        String description = "LOCCOC " + tier.getCode();
        if (description.length() > 25) {
            description = description.substring(0, 25);
        }

        Optional<PaymentCheckoutAttempt> knownAttempt = checkoutAttemptRepo
                .findByUserIdAndIdempotencyKey(canonicalUserId, normalizedIdempotencyKey);
        Optional<PaymentTransaction> existingTransaction = knownAttempt
                .map(attempt -> paymentRepo.findById(attempt.getTransactionId())
                        .orElseThrow(() -> new IllegalStateException(
                                "Checkout attempt points to a missing payment transaction")))
                .or(() -> paymentRepo.findByUserIdAndIdempotencyKey(canonicalUserId, normalizedIdempotencyKey));

        List<PaymentTransaction> openPayments = paymentRepo
                .findByUserIdAndStatusOrderByCreatedAtAsc(canonicalUserId, "PENDING");
        if (existingTransaction.isPresent()) {
            PaymentTransaction existing = existingTransaction.get();
            if (!existing.getTierId().equals(tierId)) {
                throw new ConflictException("Idempotency-Key was already used for a different tier");
            }
            if (!"PENDING".equalsIgnoreCase(existing.getStatus())) {
                throw new ConflictException("This Idempotency-Key belongs to a completed checkout");
            }
            closePendingPayments(openPayments, existing.getId());
            return reusePendingCheckout(
                    existing,
                    tierId,
                    description,
                    normalizedIdempotencyKey,
                    knownAttempt.isEmpty()
            );
        }

        boolean existingCheckoutResolved = false;
        if (openPayments.size() == 1) {
            PaymentTransaction openPayment = openPayments.get(0);
            if (openPayment.getTierId().equals(tierId)) {
                if (isReusablePendingCheckout(openPayment)) {
                    rememberCheckoutAttempt(canonicalUserId, normalizedIdempotencyKey, openPayment.getId());
                    return existingCheckout(openPayment, tierId, description);
                }
                existingCheckoutResolved = true;
            }
        }

        if (!existingCheckoutResolved) {
            closePendingPayments(openPayments, null);
        }

        Instant expiresAt = Instant.now()
                .plus(Duration.ofMinutes(checkoutExpirationMinutes))
                .truncatedTo(ChronoUnit.SECONDS);
        long orderCode = orderCodeGenerator.nextOrderCode();
        PaymentLinkItem item = PaymentLinkItem.builder()
                .name("Tier " + tier.getCode())
                .quantity(1)
                .price(amount)
                .build();

        CreatePaymentLinkRequest paymentData = CreatePaymentLinkRequest.builder()
                .orderCode(orderCode)
                .amount(amount)
                .description(description)
                .returnUrl(returnUrl)
                .cancelUrl(cancelUrl)
                .expiredAt(expiresAt.getEpochSecond())
                .items(List.of(item))
                .build();

        PaymentTransaction tx;
        try {
            tx = transactionWriter.createPending(
                    orderCode,
                    canonicalUserId,
                    normalizedIdempotencyKey,
                    tierId,
                    BigDecimal.valueOf(amount),
                    expiresAt
            );
        } catch (DataIntegrityViolationException ex) {
            Optional<PaymentTransaction> concurrentRequest = paymentRepo
                    .findByUserIdAndIdempotencyKey(canonicalUserId, normalizedIdempotencyKey);
            if (concurrentRequest.isPresent()) {
                rememberCheckoutAttempt(
                        canonicalUserId,
                        normalizedIdempotencyKey,
                        concurrentRequest.get().getId()
                );
                return existingCheckout(concurrentRequest.get(), tierId, description);
            }
            throw ex;
        }
        rememberCheckoutAttempt(canonicalUserId, normalizedIdempotencyKey, tx.getId());

        CreatePaymentLinkResponse responseData;
        try {
            responseData = payOS.paymentRequests().create(paymentData);
        } catch (Exception e) {
            try {
                transactionWriter.markFailed(tx.getId());
            } catch (RuntimeException persistenceException) {
                persistenceException.addSuppressed(e);
                throw persistenceException;
            }
            log.error("Failed to create PayOS payment link for orderCode {}", orderCode, e);
            throw new PaymentProviderException("Failed to initiate payment with PayOS", e);
        }

        transactionWriter.markCheckoutCreated(tx.getId(), responseData.getCheckoutUrl(), responseData.getQrCode());
        log.info("Created PayOS link for orderCode: {}", orderCode);
        return CheckoutResponse.builder()
                .orderCode(orderCode)
                .checkoutUrl(responseData.getCheckoutUrl())
                .qrCode(responseData.getQrCode())
                .amount(amount)
                .description(description)
                .expiresAt(expiresAt)
                .tierCode(SubscriptionService.displayCode(tier))
                .status("PENDING")
                .build();
    }

    private CheckoutResponse reusePendingCheckout(
            PaymentTransaction transaction,
            Long requestedTierId,
            String description,
            String idempotencyKey,
            boolean rememberAttempt
    ) {
        PaymentLink providerLink = getPayOSLink(transaction.getOrderCode());
        if (providerLink.getStatus() == PaymentLinkStatus.PAID) {
            throw new ConflictException("This payment is completing; refresh its status before starting another checkout");
        }
        if (isProviderPaymentOpen(providerLink)
                && !hasExpired(transaction)) {
            if (rememberAttempt) {
                rememberCheckoutAttempt(transaction.getUserId(), idempotencyKey, transaction.getId());
            }
            return existingCheckout(transaction, requestedTierId, description);
        }

        if (isProviderPaymentOpen(providerLink)) {
            closePendingPayment(transaction);
        } else {
            synchronizeNonPaidProviderTerminalStatus(transaction, providerLink);
        }
        throw new ConflictException("This checkout has expired or ended; start a new checkout with a new Idempotency-Key");
    }

    private boolean isReusablePendingCheckout(PaymentTransaction transaction) {
        PaymentLink providerLink = getPayOSLink(transaction.getOrderCode());
        if (providerLink.getStatus() == PaymentLinkStatus.PAID) {
            throw new ConflictException("An existing payment is completing; refresh its status before starting another checkout");
        }
        if (isProviderPaymentOpen(providerLink) && !hasExpired(transaction)) {
            return true;
        }
        if (isProviderPaymentOpen(providerLink)) {
            closePendingPayment(transaction);
        } else {
            synchronizeNonPaidProviderTerminalStatus(transaction, providerLink);
        }
        return false;
    }

    private boolean isProviderPaymentOpen(PaymentLink providerLink) {
        return providerLink.getStatus() == PaymentLinkStatus.PENDING
                || providerLink.getStatus() == PaymentLinkStatus.PROCESSING;
    }

    private void closePendingPayments(List<PaymentTransaction> openPayments, Long excludedTransactionId) {
        ConflictException blockingPayment = null;
        for (PaymentTransaction payment : openPayments) {
            if (payment.getId().equals(excludedTransactionId)) {
                continue;
            }
            try {
                closePendingPayment(payment);
            } catch (ConflictException e) {
                if (blockingPayment == null) {
                    blockingPayment = e;
                }
            }
        }
        if (blockingPayment != null) {
            throw blockingPayment;
        }
    }

    private void closePendingPayment(PaymentTransaction transaction) {
        PaymentLink providerLink = getPayOSLink(transaction.getOrderCode());
        if (providerLink.getStatus() == PaymentLinkStatus.PAID) {
            throw new ConflictException("An existing payment is completing; refresh its status before starting another checkout");
        }
        if (providerLink.getStatus() == PaymentLinkStatus.PROCESSING) {
            throw new ConflictException("PayOS is processing the existing payment; check its status before changing plans");
        }
        if (providerLink.getStatus() != PaymentLinkStatus.PENDING) {
            synchronizeNonPaidProviderTerminalStatus(transaction, providerLink);
            return;
        }

        PaymentLink cancelledLink;
        try {
            cancelledLink = payOS.paymentRequests().cancel(
                    transaction.getOrderCode(),
                    "Replaced by a newer checkout"
            );
        } catch (Exception cancellationFailure) {
            PaymentLink latestLink = null;
            try {
                latestLink = getPayOSLink(transaction.getOrderCode());
            } catch (RuntimeException recoveryFailure) {
                cancellationFailure.addSuppressed(recoveryFailure);
            }
            if (latestLink != null) {
                if (latestLink.getStatus() == PaymentLinkStatus.PAID) {
                    throw new ConflictException(
                            "The existing payment completed while cancellation was in progress; refresh its status"
                    );
                }
                if (latestLink.getStatus() != PaymentLinkStatus.PENDING
                        && latestLink.getStatus() != PaymentLinkStatus.PROCESSING) {
                    synchronizeNonPaidProviderTerminalStatus(transaction, latestLink);
                    return;
                }
            }
            log.error(
                    "Failed to cancel superseded PayOS payment for orderCode {}",
                    transaction.getOrderCode(),
                    cancellationFailure
            );
            throw new PaymentProviderException(
                    "Unable to safely replace the existing pending payment",
                    cancellationFailure
            );
        }

        if (cancelledLink == null || !transaction.getOrderCode().equals(cancelledLink.getOrderCode())) {
            throw new PaymentProviderException(
                    "PayOS returned an invalid cancellation response",
                    new IllegalStateException("Cancellation response did not match the order")
            );
        }
        if (cancelledLink.getStatus() == PaymentLinkStatus.PAID) {
            throw new ConflictException(
                    "The existing payment completed while cancellation was in progress; refresh its status"
            );
        }
        if (cancelledLink.getStatus() == PaymentLinkStatus.PENDING
                || cancelledLink.getStatus() == PaymentLinkStatus.PROCESSING) {
            throw new ConflictException("PayOS has not confirmed cancellation of the existing payment");
        }
        synchronizeNonPaidProviderTerminalStatus(transaction, cancelledLink);
    }

    private void synchronizeNonPaidProviderTerminalStatus(
            PaymentTransaction transaction,
            PaymentLink providerLink
    ) {
        String localStatus;
        if (providerLink.getStatus() == PaymentLinkStatus.CANCELLED) {
            localStatus = "CANCELLED";
        } else if (providerLink.getStatus() == PaymentLinkStatus.EXPIRED
                || providerLink.getStatus() == PaymentLinkStatus.FAILED) {
            localStatus = "FAILED";
        } else {
            throw new ConflictException("PayOS has not confirmed a terminal status for the existing payment");
        }
        int changed = transactionWriter.transitionPendingPaymentStatus(transaction.getId(), localStatus);
        if (changed == 0) {
            PaymentTransaction latest = paymentRepo.findById(transaction.getId())
                    .orElseThrow(() -> new IllegalStateException(
                            "Payment disappeared while synchronizing its PayOS status"));
            if ("PENDING".equalsIgnoreCase(latest.getStatus())
                    || "SUCCESS".equalsIgnoreCase(latest.getStatus())) {
                throw new ConflictException("The existing payment status changed concurrently; check it before retrying");
            }
        }
    }

    private void rememberCheckoutAttempt(String userId, String idempotencyKey, Long transactionId) {
        if (checkoutAttemptRepo.findByUserIdAndIdempotencyKey(userId, idempotencyKey).isPresent()) {
            return;
        }
        checkoutAttemptRepo.saveAndFlush(PaymentCheckoutAttempt.builder()
                .userId(userId)
                .idempotencyKey(idempotencyKey)
                .transactionId(transactionId)
                .build());
    }

    public Optional<PaymentTransactionResponse> getPayment(
            Long orderCode,
            String userId,
            boolean admin,
            boolean verifyProvider
    ) {
        String canonicalUserId = PaymentSecurity.requireCanonicalUserId(userId);
        if (orderCode == null || orderCode <= 0) {
            throw new IllegalArgumentException("orderCode must be positive");
        }
        Optional<PaymentTransaction> transaction = admin
                ? paymentRepo.findByOrderCode(orderCode)
                : paymentRepo.findByOrderCodeAndUserId(orderCode, canonicalUserId);
        if (verifyProvider && transaction.isPresent()) {
            reconcilePaidTransaction(transaction.get());
            transaction = admin
                    ? paymentRepo.findByOrderCode(orderCode)
                    : paymentRepo.findByOrderCodeAndUserId(orderCode, canonicalUserId);
        }
        if (transaction.isPresent()
                && "PENDING".equalsIgnoreCase(transaction.get().getStatus())
                && hasExpired(transaction.get())) {
            if (!verifyProvider) {
                reconcilePaidTransaction(transaction.get());
                transaction = admin
                        ? paymentRepo.findByOrderCode(orderCode)
                        : paymentRepo.findByOrderCodeAndUserId(orderCode, canonicalUserId);
            }
            if (transaction.isPresent()
                    && "PENDING".equalsIgnoreCase(transaction.get().getStatus())) {
                LocalDateTime now = LocalDateTime.now();
                transactionWriter.markExpired(
                        transaction.get().getId(),
                        Instant.now(),
                        now.minusMinutes(checkoutExpirationMinutes)
                );
                transaction = admin
                        ? paymentRepo.findByOrderCode(orderCode)
                        : paymentRepo.findByOrderCodeAndUserId(orderCode, canonicalUserId);
            }
        }
        return transaction.map(PaymentTransactionResponse::fromEntity);
    }

    public Optional<CheckoutResponse> current(String userId) {
        String canonicalUserId = PaymentSecurity.requireCanonicalUserId(userId);
        Optional<PaymentTransaction> latest =
                paymentRepo.findFirstByUserIdOrderByIdDesc(canonicalUserId);
        if (latest.isEmpty()) {
            return Optional.empty();
        }

        PaymentTransaction transaction = latest.get();
        if ("PENDING".equalsIgnoreCase(transaction.getStatus())) {
            PaymentLink providerLink = getPayOSLink(transaction.getOrderCode());
            PaymentTransactionResponse synchronizedPayment =
                    synchronizeProviderTerminalStatus(transaction, providerLink);
            if (synchronizedPayment == null && hasExpired(transaction)) {
                transactionWriter.markExpired(
                        transaction.getId(),
                        Instant.now(),
                        LocalDateTime.now().minusMinutes(checkoutExpirationMinutes)
                );
            }
            transaction = paymentRepo.findById(transaction.getId())
                    .orElseThrow(() -> new IllegalStateException(
                            "Payment disappeared while refreshing current checkout"));
        }

        Long currentOrderCode = transaction.getOrderCode();
        Long currentTierId = transaction.getTierId();
        Tier tier = tierRepository.findById(currentTierId)
                .orElseThrow(() -> new IllegalStateException(
                        "Tier is missing for current payment " + currentOrderCode));
        String description = "LOCCOC " + tier.getCode();
        if (description.length() > 25) {
            description = description.substring(0, 25);
        }
        CheckoutResponse response = CheckoutResponse.fromTransaction(
                transaction,
                description,
                SubscriptionService.displayCode(tier)
        );
        response.setExpiresAt(resolveExpiresAt(transaction));
        return Optional.of(response);
    }

    public Optional<PaymentTransactionResponse> cancelPayment(Long orderCode, String userId) {
        String canonicalUserId = PaymentSecurity.requireCanonicalUserId(userId);
        if (orderCode == null || orderCode <= 0) {
            throw new IllegalArgumentException("orderCode must be positive");
        }

        Optional<PaymentTransaction> transaction = paymentRepo.findByOrderCodeAndUserId(
                orderCode,
                canonicalUserId
        );
        if (transaction.isEmpty()) {
            return Optional.empty();
        }
        PaymentTransaction payment = transaction.get();
        if (!"PENDING".equalsIgnoreCase(payment.getStatus())) {
            return transaction.map(PaymentTransactionResponse::fromEntity);
        }
        if (!"PAYOS".equalsIgnoreCase(payment.getProvider())) {
            throw new ConflictException("This payment cannot be cancelled through PayOS");
        }

        PaymentLink providerLink = getPayOSLink(orderCode);
        PaymentTransactionResponse synchronizedPayment = synchronizeProviderTerminalStatus(
                payment,
                providerLink
        );
        if (synchronizedPayment != null) {
            return Optional.of(requireTerminalPayment(synchronizedPayment));
        }
        if (providerLink.getStatus() != PaymentLinkStatus.PENDING) {
            throw new ConflictException("PayOS is processing this payment; check its status before cancelling");
        }

        PaymentLink cancelledLink;
        try {
            cancelledLink = payOS.paymentRequests().cancel(orderCode, "User requested cancellation");
        } catch (Exception cancellationFailure) {
            try {
                PaymentLink latestLink = getPayOSLink(orderCode);
                PaymentTransactionResponse recovered = synchronizeProviderTerminalStatus(payment, latestLink);
                if (recovered != null && !"PENDING".equalsIgnoreCase(recovered.status())) {
                    return Optional.of(recovered);
                }
            } catch (RuntimeException recoveryFailure) {
                cancellationFailure.addSuppressed(recoveryFailure);
            }
            log.error("Failed to cancel PayOS payment for orderCode {}", orderCode, cancellationFailure);
            throw new PaymentProviderException("Unable to cancel payment with PayOS", cancellationFailure);
        }

        if (cancelledLink == null || !orderCode.equals(cancelledLink.getOrderCode())) {
            throw new PaymentProviderException(
                    "PayOS returned an invalid cancellation response",
                    new IllegalStateException("Cancellation response did not match the order")
            );
        }
        synchronizedPayment = synchronizeProviderTerminalStatus(payment, cancelledLink);
        if (synchronizedPayment == null) {
            throw new ConflictException("PayOS has not confirmed cancellation; keep checking the payment status");
        }
        return Optional.of(requireTerminalPayment(synchronizedPayment));
    }

    private PaymentLink getPayOSLink(Long orderCode) {
        PaymentLink providerLink;
        try {
            providerLink = payOS.paymentRequests().get(orderCode);
        } catch (Exception e) {
            log.error("Failed to verify PayOS payment before cancellation for orderCode {}", orderCode, e);
            throw new PaymentProviderException("Unable to verify payment status with PayOS", e);
        }
        if (providerLink == null || !orderCode.equals(providerLink.getOrderCode())) {
            throw new PaymentProviderException(
                    "PayOS returned an invalid payment status",
                    new IllegalStateException("Payment status response did not match the order")
            );
        }
        return providerLink;
    }

    private PaymentTransactionResponse synchronizeProviderTerminalStatus(
            PaymentTransaction transaction,
            PaymentLink providerLink
    ) {
        PaymentLinkStatus providerStatus = providerLink.getStatus();
        if (providerStatus == PaymentLinkStatus.PAID) {
            reconcilePaidTransaction(transaction);
        } else if (providerStatus == PaymentLinkStatus.CANCELLED) {
            transactionWriter.transitionPendingPaymentStatus(transaction.getId(), "CANCELLED");
        } else if (providerStatus == PaymentLinkStatus.EXPIRED
                || providerStatus == PaymentLinkStatus.FAILED) {
            transactionWriter.transitionPendingPaymentStatus(transaction.getId(), "FAILED");
        } else {
            return null;
        }
        return paymentRepo.findByOrderCodeAndUserId(transaction.getOrderCode(), transaction.getUserId())
                .map(PaymentTransactionResponse::fromEntity)
                .orElseThrow(() -> new IllegalStateException("Payment disappeared while synchronizing PayOS status"));
    }

    private PaymentTransactionResponse requireTerminalPayment(PaymentTransactionResponse payment) {
        if ("PENDING".equalsIgnoreCase(payment.status())) {
            throw new ConflictException(
                    "PayOS reported a paid or terminal payment that has not yet been verified locally"
            );
        }
        return payment;
    }

    private boolean hasExpired(PaymentTransaction transaction) {
        Instant now = Instant.now();
        if (transaction.getExpiresAt() != null) {
            return !transaction.getExpiresAt().isAfter(now);
        }
        LocalDateTime createdAt = transaction.getCreatedAt();
        return createdAt != null
                && !createdAt.plusMinutes(checkoutExpirationMinutes).isAfter(LocalDateTime.now());
    }

    private void reconcilePaidTransaction(PaymentTransaction transaction) {
        if (!"PENDING".equalsIgnoreCase(transaction.getStatus())
                || !"PAYOS".equalsIgnoreCase(transaction.getProvider())) {
            return;
        }

        PaymentLink providerLink;
        try {
            providerLink = payOS.paymentRequests().get(transaction.getOrderCode());
        } catch (Exception e) {
            log.error("Failed to verify PayOS payment status for orderCode {}", transaction.getOrderCode(), e);
            throw new PaymentProviderException("Unable to verify payment status with PayOS", e);
        }
        if (providerLink == null
                || !transaction.getOrderCode().equals(providerLink.getOrderCode())
                || providerLink.getStatus() != PaymentLinkStatus.PAID) {
            return;
        }

        long expectedAmount;
        try {
            expectedAmount = transaction.getAmount().longValueExact();
        } catch (ArithmeticException | NullPointerException e) {
            log.error("Stored payment amount is invalid for orderCode {}", transaction.getOrderCode(), e);
            throw new IllegalStateException("Stored payment amount is invalid", e);
        }
        Long paidAmount = providerLink.getAmountPaid();
        if (providerLink.getAmount() == null
                || providerLink.getAmount() != expectedAmount
                || paidAmount == null
                || paidAmount != expectedAmount) {
            log.warn("PayOS reports a paid amount mismatch for orderCode {}", transaction.getOrderCode());
            return;
        }

        String reference = providerLink.getTransactions() == null
                ? null
                : providerLink.getTransactions().stream()
                        .map(vn.payos.model.v2.paymentRequests.Transaction::getReference)
                        .filter(value -> value != null && !value.isBlank())
                        .findFirst()
                        .orElse(null);
        subscriptionService.processPaymentWebhook(
                transaction.getOrderCode(),
                paidAmount,
                reference,
                "SUCCESS"
        );
        log.info("Reconciled successful PayOS payment for orderCode {}", transaction.getOrderCode());
    }

    public Page<PaymentTransactionResponse> getPaymentHistory(
            String userId,
            boolean admin,
            Pageable pageable
    ) {
        String canonicalUserId = PaymentSecurity.requireCanonicalUserId(userId);
        Page<PaymentTransaction> transactions = admin
                ? paymentRepo.findAll(pageable)
                : paymentRepo.findByUserId(canonicalUserId, pageable);
        return transactions.map(PaymentTransactionResponse::fromEntity);
    }

    public List<TierCatalogResponse> getAvailableTiers(String userId) {
        PaymentSecurity.requireCanonicalUserId(userId);
        return tierRepository.findByIsActiveTrueOrderByPriceAsc().stream()
                .map(TierCatalogResponse::fromEntity)
                .toList();
    }

    private CheckoutResponse existingCheckout(
            PaymentTransaction transaction,
            Long requestedTierId,
            String description
    ) {
        if (!transaction.getTierId().equals(requestedTierId)) {
            throw new ConflictException("Idempotency-Key was already used for a different tier");
        }
        if (transaction.getCheckoutUrl() == null) {
            if ("PENDING".equalsIgnoreCase(transaction.getStatus())) {
                try {
                    PaymentLink providerLink = payOS.paymentRequests().get(String.valueOf(transaction.getOrderCode()));
                    if (providerLink != null
                            && (providerLink.getStatus() == vn.payos.model.v2.paymentRequests.PaymentLinkStatus.PENDING
                                || providerLink.getStatus() == vn.payos.model.v2.paymentRequests.PaymentLinkStatus.PROCESSING)
                            && providerLink.getId() != null
                            && providerLink.getId().matches("[A-Za-z0-9-]{16,80}")) {
                        String checkoutUrl = "https://pay.payos.vn/web/" + providerLink.getId();
                        transactionWriter.markCheckoutCreated(transaction.getId(), checkoutUrl, null);
                        return CheckoutResponse.builder()
                                .orderCode(transaction.getOrderCode())
                                .checkoutUrl(checkoutUrl)
                                .amount(transaction.getAmount().longValueExact())
                                .description(description)
                                .expiresAt(resolveExpiresAt(transaction))
                                .tierCode(SubscriptionService.displayCode(
                                        tierRepository.findById(requestedTierId)
                                                .orElseThrow(() -> new IllegalStateException(
                                                        "Tier is missing for checkout"))))
                                .status(transaction.getStatus())
                                .build();
                    }
                } catch (Exception e) {
                    log.warn("Unable to recover PayOS checkout link for orderCode {}", transaction.getOrderCode());
                    throw new PaymentProviderException("Unable to recover existing checkout with PayOS", e);
                }
            }
            throw new ConflictException("Checkout request with this Idempotency-Key is already being processed or failed");
        }
        Tier tier = tierRepository.findById(requestedTierId)
                .orElseThrow(() -> new IllegalStateException("Tier is missing for checkout"));
        CheckoutResponse response = CheckoutResponse.fromTransaction(
                transaction,
                description,
                SubscriptionService.displayCode(tier)
        );
        response.setExpiresAt(resolveExpiresAt(transaction));
        return response;
    }

    private Instant resolveExpiresAt(PaymentTransaction transaction) {
        if (transaction.getExpiresAt() != null) {
            return transaction.getExpiresAt();
        }
        if (transaction.getCreatedAt() == null) {
            return null;
        }
        return transaction.getCreatedAt()
                .atZone(ZoneId.systemDefault())
                .toInstant()
                .plus(Duration.ofMinutes(checkoutExpirationMinutes));
    }

    private String validateIdempotencyKey(String idempotencyKey) {
        if (idempotencyKey == null || idempotencyKey.isBlank() || idempotencyKey.length() > 100) {
            throw new IllegalArgumentException("Idempotency-Key must contain 1 to 100 characters");
        }
        return idempotencyKey.trim();
    }
}
