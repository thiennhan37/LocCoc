package com.loccoc.post_service.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/** Sổ ghi các lần gọi AI chỉnh ảnh: chống gọi trùng và giới hạn số lần. Không lưu ảnh. */
@Entity
@Table(
    name = "ai_preview_attempts",
    indexes = @Index(name = "idx_ai_attempt_owner_created", columnList = "owner_id,created_at"))
public class AiPreviewAttempt {

  /** Chính là requestId của client, nên khóa chính sẽ chặn việc dùng lại cùng một mã. */
  @Id private UUID id;

  @Column(name = "owner_id", nullable = false)
  private UUID ownerId;

  @Column(name = "created_at", nullable = false)
  private Instant createdAt;

  protected AiPreviewAttempt() {}

  public AiPreviewAttempt(UUID id, UUID ownerId) {
    this.id = id;
    this.ownerId = ownerId;
    this.createdAt = Instant.now();
  }
}
