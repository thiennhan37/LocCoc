package com.loccoc.post_service.entity;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;
import lombok.Getter;

@Entity
@Getter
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

  protected PostComment() {}

  public PostComment(UUID postId, UUID parentId, UUID authorId, UUID requestId,
      String authorName, String body) {
    this.id = UUID.randomUUID();
    this.postId = postId;
    this.parentId = parentId;
    this.authorId = authorId;
    this.requestId = requestId;
    this.authorName = authorName;
    this.body = body;
    this.createdAt = Instant.now();
  }

  public boolean visible() {
    return hiddenAt == null && deletedAt == null;
  }

  public void edit(String body) {
    if (body.equals(this.body)) return;
    this.body = body;
    editedAt = Instant.now();
  }

  public void hide() {
    if (hiddenAt == null) hiddenAt = Instant.now();
  }

  public void delete() {
    if (deletedAt != null) return;
    deletedAt = Instant.now();
    body = null;
  }
}
