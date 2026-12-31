package com.loccoc.post_service.entity;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;
import lombok.Getter;
import org.hibernate.annotations.DynamicUpdate;

@Entity
@Getter
@DynamicUpdate
@Table(name = "post_comments",
    uniqueConstraints = @UniqueConstraint(name = "uq_post_comments_request",
        columnNames = {"post_id", "author_id", "request_id"}),
    indexes = {
        @Index(name = "idx_post_comments_thread", columnList = "post_id,parent_id,created_at,id"),
        @Index(name = "idx_post_comments_author", columnList = "author_id")
    })
public class PostComment {
  @Id private UUID id;
  @Column(name = "post_id", nullable = false) private UUID postId;
  @Column(name = "parent_id") private UUID parentId;
  @Column(name = "author_id", nullable = false) private UUID authorId;
  @Column(name = "request_id", nullable = false) private UUID requestId;
  @Column(name = "author_name", nullable = false, length = 256) private String authorName;
  @Column(columnDefinition = "text") private String body;
  @Column(name = "created_at", nullable = false) private Instant createdAt;
  @Column(name = "edited_at") private Instant editedAt;
  @Column(name = "hidden_at") private Instant hiddenAt;
  @Column(name = "deleted_at") private Instant deletedAt;

  @Column(nullable=false, columnDefinition="varchar(24) default 'APPROVED'")
  private String moderationStatus = "PENDING_REVIEW";
  @Column(nullable=false, columnDefinition="varchar(24) default 'legacy'")
  private String moderationPolicy = "manual-v1";
  @Column(nullable=false, columnDefinition="integer default 1")
  private int contentVersion = 1;
  @Column(columnDefinition="text") private String prediction;
  @Column(length=32) private String moderationReason;
  @Column(nullable=false, columnDefinition="boolean default false")
  private boolean reviewRequested;

  @Enumerated(EnumType.STRING)
  @Column(length=16) private CommentDisplayLevel displayLevel;

  public void recordPrediction(String value) { prediction = value; }
  public void recordAutomaticDecision(CommentDisplayLevel level, String reason, String prediction) {
    this.displayLevel = level;
    this.moderationReason = reason;
    this.prediction = prediction;
    moderationStatus = level == null ? "UNKNOWN" : "APPROVED";
  }

  private void startModeration(boolean manualReview) {
    moderationPolicy = manualReview ? "manual-v1" : "auto-v4";
    moderationStatus = manualReview ? "PENDING_REVIEW" : "UNKNOWN";
    moderationReason = manualReview ? null : "AI_PENDING";
    displayLevel = null;
    prediction = null;
    reviewRequested = false;
  }

  public enum ModerationAction {
    CONFIRM, UNCERTAIN_CONFIRM, BLOCKED, UNCERTAIN_BLOCKED, SHORTEN, RETRY, PENDING, PUBLISH
  }

  public ModerationAction moderationAction() {
    if (!"auto-v4".equals(moderationPolicy) || !"UNKNOWN".equals(moderationStatus)
        || moderationReason == null) return null;
    return switch (moderationReason) {
      case "OFFENSIVE_CONFIRM" -> ModerationAction.CONFIRM;
      case "LOW_CONFIDENCE_CONFIRM" -> ModerationAction.UNCERTAIN_CONFIRM;
      case "HATE_BLOCKED" -> ModerationAction.BLOCKED;
      case "LOW_CONFIDENCE" -> ModerationAction.UNCERTAIN_BLOCKED;
      case "TRUNCATED" -> ModerationAction.SHORTEN;
      case "AI_UNAVAILABLE", "MODEL_VERSION_MISMATCH", "INVALID_PREDICTION" -> ModerationAction.RETRY;
      case "AI_PENDING" -> ModerationAction.PENDING;
      case "REVIEW_APPROVED" -> ModerationAction.PUBLISH;
      default -> null;
    };
  }

  public boolean acceptsReviewRequest() {
    return switch (moderationReason == null ? "" : moderationReason) {
      case "OFFENSIVE_CONFIRM", "LOW_CONFIDENCE_CONFIRM", "HATE_BLOCKED", "LOW_CONFIDENCE" ->
          "auto-v4".equals(moderationPolicy);
      default -> false;
    };
  }

  public void requestReview() { reviewRequested = true; }

  public void retryModeration() { moderationReason = "AI_PENDING"; }

  public void confirmPublication() {
    if (moderationAction() != ModerationAction.PUBLISH) displayLevel = CommentDisplayLevel.OFFENSIVE;
    moderationStatus = "APPROVED";
  }

  public void resolveRequestedReview(CommentDisplayLevel level) {
    if (level == null || level == CommentDisplayLevel.HATE) {
      review(null);
      moderationReason = "REVIEW_REJECTED";
    } else if ("APPROVED".equals(moderationStatus)) {
      review(level);
      moderationReason = "REVIEW_APPROVED";
    } else {
      displayLevel = level;
      moderationReason = "REVIEW_APPROVED";
    }
  }

  public void review(CommentDisplayLevel level) {
    displayLevel = level;
    moderationStatus = level == null ? "REJECTED" : "APPROVED";
  }

  protected PostComment() {}

  public PostComment(UUID postId, UUID parentId, UUID authorId, UUID requestId,
      String authorName, String body, boolean manualReview) {
    this.id = UUID.randomUUID();
    this.postId = postId;
    this.parentId = parentId;
    this.authorId = authorId;
    this.requestId = requestId;
    this.authorName = authorName;
    this.body = body;
    this.createdAt = Instant.now();
    startModeration(manualReview);
  }

  public boolean visible() {
    return hiddenAt == null && deletedAt == null;
  }

  public void edit(String body, boolean manualReview) {
    if (body.equals(this.body)) return;
    this.body = body;
    contentVersion++;
    startModeration(manualReview);
    editedAt = Instant.now();
  }

  public void hide() {
    if (hiddenAt == null) hiddenAt = Instant.now();
  }

  public void delete() {
    if (deletedAt != null) return;
    deletedAt = Instant.now();
    body = null;
    prediction = null;
  }
}
