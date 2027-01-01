package com.loccoc.post_service.entity;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name="comment_reviews", uniqueConstraints=@UniqueConstraint(columnNames={"comment_id","content_version"}))
public class CommentReview {
  @Id private UUID id;
  @Column(name="comment_id", nullable=false) private UUID commentId;
  @Column(name="content_version", nullable=false) private int version;
  @Column(name="reviewer_id", nullable=false) private UUID reviewerId;
  @Column(nullable=false) private String decision;
  @Enumerated(EnumType.STRING)
  @Column(length=16) private CommentDisplayLevel displayLevel;
  @Column(name="reviewed_at", nullable=false) private Instant reviewedAt;
}
