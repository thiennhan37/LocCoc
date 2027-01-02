package com.loccoc.admin.repository;

import com.loccoc.admin.model.entity.AdminOutboxEvent;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import jakarta.persistence.LockModeType;

import java.util.List;
import java.util.Optional;

public interface AdminOutboxEventRepository extends JpaRepository<AdminOutboxEvent, String> {
    List<AdminOutboxEvent> findTop50ByDeliveredAtIsNullOrderByCreatedAtAsc();

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select event from AdminOutboxEvent event where event.eventId = :eventId")
    Optional<AdminOutboxEvent> findByIdForUpdate(@Param("eventId") String eventId);
}
