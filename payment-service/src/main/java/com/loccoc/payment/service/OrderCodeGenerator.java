package com.loccoc.payment.service;

import com.loccoc.payment.model.entity.PaymentOrderCodeReservation;
import com.loccoc.payment.repository.PaymentOrderCodeReservationRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import jakarta.annotation.PostConstruct;

@Service
@RequiredArgsConstructor
public class OrderCodeGenerator {

    private final PaymentOrderCodeReservationRepository reservationRepository;
    private final JdbcTemplate jdbcTemplate;

    @PostConstruct
    void seedSequenceFromExistingOrders() {
        jdbcTemplate.update("""
                INSERT IGNORE INTO payment_order_code_sequence (id)
                SELECT seed.max_order_code
                FROM (SELECT COALESCE(MAX(order_code), 0) AS max_order_code FROM payment_transactions) seed
                WHERE seed.max_order_code > 0
                """);
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public long nextOrderCode() {
        Long id = reservationRepository.saveAndFlush(new PaymentOrderCodeReservation()).getId();
        if (id == null || id <= 0) {
            throw new IllegalStateException("Failed to allocate a valid payment order code");
        }
        return id;
    }
}
