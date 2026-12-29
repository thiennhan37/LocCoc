package com.loccoc.post_service.dto;

import com.loccoc.post_service.entity.CommentDisplayLevel;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

public record PostCommentResponse(UUID id, UUID parentId, String authorName, String body,
    Instant createdAt, Instant editedAt, long replyCount, boolean canEdit, boolean canHide, String moderationStatus, int contentVersion, CommentDisplayLevel displayLevel) {
  public record Page(List<PostCommentResponse> items, UUID nextCursor, boolean canViewAll) {}
  public enum View { DEFAULT, EXPANDED, ALL }
  public record Create(UUID requestId, UUID parentId, String body) {}
  public record Edit(String body) {}
}
