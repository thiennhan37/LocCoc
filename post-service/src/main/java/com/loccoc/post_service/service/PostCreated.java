package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.Post;
import java.time.Instant;
import java.util.UUID;

public record PostCreated(UUID eventId, UUID postId, UUID ownerId, Instant createdAt) {
  static PostCreated from(Post post) {
    return new PostCreated(UUID.randomUUID(), post.getId(), post.getOwnerId(), post.getCreatedAt());
  }
}
