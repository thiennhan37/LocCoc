package com.loccoc.payment.service;

import com.loccoc.payment.model.entity.PaymentTransaction;
import com.loccoc.payment.repository.PaymentTransactionRepository;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.util.Optional;
import java.time.LocalDateTime;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class PaymentTransactionWriterTest {

    @Mock
    private PaymentTransactionRepository paymentRepository;

    @Test
    void commitsFailedStatusThroughSeparateTransaction() throws Exception {
        PaymentTransaction transaction = PaymentTransaction.builder()
                .id(12L)
                .status("PENDING")
                .build();
        when(paymentRepository.findById(12L)).thenReturn(Optional.of(transaction));
        PaymentTransactionWriter writer = new PaymentTransactionWriter(paymentRepository);

        writer.markFailed(12L);

        assertThat(transaction.getStatus()).isEqualTo("FAILED");
        verify(paymentRepository).saveAndFlush(transaction);
        Transactional transactionBoundary = PaymentTransactionWriter.class
                .getMethod("markFailed", Long.class)
                .getAnnotation(Transactional.class);
        assertThat(transactionBoundary).isNotNull();
        assertThat(transactionBoundary.propagation()).isEqualTo(Propagation.REQUIRES_NEW);
    }

    @Test
    void doesNotChangeAlreadySuccessfulTransactionToFailed() {
        PaymentTransaction transaction = PaymentTransaction.builder()
                .id(12L)
                .status("SUCCESS")
                .build();
        when(paymentRepository.findById(12L)).thenReturn(Optional.of(transaction));
        PaymentTransactionWriter writer = new PaymentTransactionWriter(paymentRepository);

        writer.markFailed(12L);

        assertThat(transaction.getStatus()).isEqualTo("SUCCESS");
        verify(paymentRepository, never()).saveAndFlush(transaction);
    }

    @Test
    void cancelsOnlyPendingPaymentsThroughASeparateTransaction() throws Exception {
        PaymentTransactionWriter writer = new PaymentTransactionWriter(paymentRepository);

        writer.transitionPendingPaymentStatus(12L, "CANCELLED");

        verify(paymentRepository).transitionPendingPaymentStatus(
                org.mockito.ArgumentMatchers.eq(12L),
                org.mockito.ArgumentMatchers.eq("CANCELLED"),
                org.mockito.ArgumentMatchers.any(LocalDateTime.class)
        );
        Transactional transactionBoundary = PaymentTransactionWriter.class
                .getMethod("transitionPendingPaymentStatus", Long.class, String.class)
                .getAnnotation(Transactional.class);
        assertThat(transactionBoundary).isNotNull();
        assertThat(transactionBoundary.propagation()).isEqualTo(Propagation.REQUIRES_NEW);
    }
}
