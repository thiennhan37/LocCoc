package com.loccoc.post_service.entity;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;
import lombok.Getter;

@Entity
@Getter
@Table(name = "comment_review_requests",
    uniqueConstraints = @UniqueConstraint(columnNames = {"comment_id", "content_version"}))
public class CommentReviewRequest {
  @Id private UUID id;
  @Column(nullable = false) private UUID commentId;
  @Column(nullable = false) private int contentVersion;
  @Column(nullable = false, columnDefinition = "text") private String body;
  @Column(columnDefinition = "text") private String prediction;
  @Column(nullable = false, length = 24) private String moderationPolicy;
  @Column(nullable = false) private Instant requestedAt;

  protected CommentReviewRequest() {}

  public CommentReviewRequest(PostComment comment) {
    id = UUID.randomUUID();
    commentId = comment.getId();
    contentVersion = comment.getContentVersion();
    body = comment.getBody();
    prediction = comment.getPrediction();
    moderationPolicy = comment.getModerationPolicy();
    requestedAt = Instant.now();
  }
}
