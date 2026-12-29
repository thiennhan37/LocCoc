package com.loccoc.post_service.dto;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

public record PostCommentResponse(UUID id, UUID parentId, String authorName, String body,
    Instant createdAt, Instant editedAt, long replyCount, boolean canEdit, boolean canHide) {
  public record Page(List<PostCommentResponse> items, UUID nextCursor) {}
  public record Create(UUID requestId, UUID parentId, String body) {}
  public record Edit(String body) {}
}
