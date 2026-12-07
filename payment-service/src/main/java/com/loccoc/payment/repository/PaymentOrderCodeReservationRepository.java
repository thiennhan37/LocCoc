package com.loccoc.payment.repository;

import com.loccoc.payment.model.entity.PaymentOrderCodeReservation;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface PaymentOrderCodeReservationRepository
        extends JpaRepository<PaymentOrderCodeReservation, Long> {
}
