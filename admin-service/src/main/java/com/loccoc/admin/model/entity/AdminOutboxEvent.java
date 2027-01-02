package com.loccoc.admin.model.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.LocalDateTime;

@Entity
@Table(name = "admin_outbox_events")
@Getter
@Setter
@NoArgsConstructor
public class AdminOutboxEvent {
    @Id
    @Column(length = 36, nullable = false)
    private String eventId;
    @Column(nullable = false, length = 249)
    private String topic;
    @Column(name = "event_key", nullable = false, length = 249)
    private String eventKey;
    @Column(nullable = false, columnDefinition = "LONGTEXT")
    private String payload;
    @Column(nullable = false)
    private LocalDateTime createdAt;
    private LocalDateTime deliveredAt;
    @Column(nullable = false)
    private int attempts;
}
