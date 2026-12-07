package com.loccoc.payment.service;

import com.loccoc.payment.model.entity.PaymentOrderCodeReservation;
import com.loccoc.payment.repository.PaymentOrderCodeReservationRepository;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.jdbc.core.JdbcTemplate;

import java.util.concurrent.atomic.AtomicLong;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class OrderCodeGeneratorTest {

    @Mock
    private PaymentOrderCodeReservationRepository reservationRepository;
    @Mock
    private JdbcTemplate jdbcTemplate;

    @Test
    void returnsDistinctDatabaseReservationIdsForConsecutiveOrders() {
        AtomicLong nextId = new AtomicLong(9000);
        when(reservationRepository.saveAndFlush(any(PaymentOrderCodeReservation.class)))
                .thenAnswer(invocation -> {
                    PaymentOrderCodeReservation reservation = invocation.getArgument(0);
                    reservation.setId(nextId.incrementAndGet());
                    return reservation;
                });
        OrderCodeGenerator generator = new OrderCodeGenerator(reservationRepository, jdbcTemplate);

        long first = generator.nextOrderCode();
        long second = generator.nextOrderCode();

        assertThat(first).isEqualTo(9001L);
        assertThat(second).isEqualTo(9002L);
        assertThat(first).isNotEqualTo(second);
        verify(reservationRepository, times(2)).saveAndFlush(any(PaymentOrderCodeReservation.class));
    }
}
