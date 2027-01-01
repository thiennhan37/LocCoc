package com.loccoc.post_service.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import java.util.UUID;

/** Emoji mà một người thả vào một bài. Mỗi người chỉ có một emoji cho mỗi bài. */
@Entity
@Table(
    name = "post_reactions",
    uniqueConstraints =
        @UniqueConstraint(
            name = "uq_post_reaction_viewer",
            columnNames = {"viewer_id", "post_id"}),
    indexes = @Index(name = "idx_post_reactions_post", columnList = "post_id"))
public class PostReaction {

  /** Có dạng "viewerId:postId", xem {@link #key}. */
  @Id
  @Column(length = 73)
  private String id;

  @Column(name = "viewer_id", nullable = false, updatable = false)
  private UUID viewerId;

  @Column(name = "post_id", nullable = false, updatable = false)
  private UUID postId;

  @Column(nullable = false, length = 8)
  private String emoji;

  protected PostReaction() {}

  public PostReaction(UUID viewerId, UUID postId, String emoji) {
    this.id = key(viewerId, postId);
    this.viewerId = viewerId;
    this.postId = postId;
    this.emoji = emoji;
  }

  public static String key(UUID viewerId, UUID postId) {
    return viewerId + ":" + postId;
  }

  public String getEmoji() {
    return emoji;
  }

  public void setEmoji(String emoji) {
    this.emoji = emoji;
  }
}
