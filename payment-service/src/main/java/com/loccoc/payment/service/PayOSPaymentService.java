package com.loccoc.payment.service;

import com.loccoc.payment.model.dto.CheckoutResponse;
import com.loccoc.payment.model.dto.PaymentTransactionResponse;
import com.loccoc.payment.model.dto.TierCatalogResponse;
import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.model.entity.Tier;
import com.loccoc.payment.exception.ConflictException;
import com.loccoc.payment.exception.PaymentProviderException;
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
import vn.payos.PayOS;
import vn.payos.model.v2.paymentRequests.CreatePaymentLinkRequest;
import vn.payos.model.v2.paymentRequests.CreatePaymentLinkResponse;
import vn.payos.model.v2.paymentRequests.PaymentLinkItem;
import vn.payos.model.v2.paymentRequests.PaymentLink;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.List;
import java.util.Optional;

@Service
@RequiredArgsConstructor
@Slf4j
public class PayOSPaymentService {

    private final PayOS payOS;
    private final TierRepository tierRepository;
    private final PaymentTransactionRepository paymentRepo;
    private final OrderCodeGenerator orderCodeGenerator;
    private final PaymentTransactionWriter transactionWriter;

    @Value("${payos.return-url:http://localhost:8080/payments/success}")
    private String returnUrl;

    @Value("${payos.cancel-url:http://localhost:8080/payments/cancel}")
    private String cancelUrl;

    public CheckoutResponse createCheckout(String userId, Long tierId, String idempotencyKey) {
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
        String description = "LOCCOC " + tier.getCode();
        if (description.length() > 25) {
            description = description.substring(0, 25);
        }

        Optional<PaymentTransaction> existingTransaction = paymentRepo
                .findByUserIdAndIdempotencyKey(canonicalUserId, normalizedIdempotencyKey);
        if (existingTransaction.isPresent()) {
            return existingCheckout(existingTransaction.get(), tierId, description);
        }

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
                .items(List.of(item))
                .build();

        PaymentTransaction tx;
        try {
            tx = transactionWriter.createPending(
                    orderCode,
                    canonicalUserId,
                    normalizedIdempotencyKey,
                    tierId,
                    BigDecimal.valueOf(amount)
            );
        } catch (DataIntegrityViolationException ex) {
            Optional<PaymentTransaction> concurrentRequest = paymentRepo
                    .findByUserIdAndIdempotencyKey(canonicalUserId, normalizedIdempotencyKey);
            if (concurrentRequest.isPresent()) {
                return existingCheckout(concurrentRequest.get(), tierId, description);
            }
            throw ex;
        }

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
                .build();
    }

    public Optional<PaymentTransactionResponse> getPayment(
            Long orderCode,
            String userId,
            boolean admin
    ) {
        String canonicalUserId = PaymentSecurity.requireCanonicalUserId(userId);
        if (orderCode == null || orderCode <= 0) {
            throw new IllegalArgumentException("orderCode must be positive");
        }
        Optional<PaymentTransaction> transaction = admin
                ? paymentRepo.findByOrderCode(orderCode)
                : paymentRepo.findByOrderCodeAndUserId(orderCode, canonicalUserId);
        return transaction.map(PaymentTransactionResponse::fromEntity);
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
                                .build();
                    }
                } catch (Exception e) {
                    log.warn("Unable to recover PayOS checkout link for orderCode {}", transaction.getOrderCode());
                    throw new PaymentProviderException("Unable to recover existing checkout with PayOS", e);
                }
            }
            throw new ConflictException("Checkout request with this Idempotency-Key is already being processed or failed");
        }
        return CheckoutResponse.fromTransaction(transaction, description);
    }

    private String validateIdempotencyKey(String idempotencyKey) {
        if (idempotencyKey == null || idempotencyKey.isBlank() || idempotencyKey.length() > 100) {
            throw new IllegalArgumentException("Idempotency-Key must contain 1 to 100 characters");
        }
        return idempotencyKey.trim();
    }
}
