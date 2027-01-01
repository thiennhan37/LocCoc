package com.loccoc.post_service.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import java.time.Instant;
import java.util.UUID;

/** Ghi nhận một người đã xem một bài (chỉ lưu lần xem đầu tiên). */
@Entity
@Table(
    name = "post_views",
    uniqueConstraints = @UniqueConstraint(columnNames = {"viewer_id", "post_id"}))
public class PostView {

  /** Có dạng "viewerId:postId", xem {@link #key}. */
  @Id
  @Column(length = 73)
  private String id;

  @Column(name = "viewer_id", nullable = false, updatable = false)
  private UUID viewerId;

  @Column(name = "post_id", nullable = false, updatable = false)
  private UUID postId;

  @Column(name = "seen_at", nullable = false, updatable = false)
  private Instant seenAt;

  protected PostView() {}

  public PostView(UUID viewerId, UUID postId, Instant seenAt) {
    this.id = key(viewerId, postId);
    this.viewerId = viewerId;
    this.postId = postId;
    this.seenAt = seenAt;
  }

  public static String key(UUID viewerId, UUID postId) {
    return viewerId + ":" + postId;
  }
}
