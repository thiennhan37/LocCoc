package com.loccoc.payment.repository;

import com.loccoc.payment.model.entity.PaymentOutboxEvent;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import jakarta.persistence.LockModeType;
import java.util.List;
import java.util.Optional;

public interface PaymentOutboxEventRepository extends JpaRepository<PaymentOutboxEvent, String> {
    List<PaymentOutboxEvent> findTop50ByDeliveredAtIsNullOrderByCreatedAtAsc();

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select event from PaymentOutboxEvent event where event.eventId = :eventId")
    Optional<PaymentOutboxEvent> findByIdForUpdate(@Param("eventId") String eventId);
}
