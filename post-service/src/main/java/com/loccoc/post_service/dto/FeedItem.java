package com.loccoc.post_service.dto;
import java.time.Instant;
import java.util.UUID;
public record FeedItem(UUID id, UUID ownerId, String mediaKey, short mediaType, String caption,
    Instant createdAt, Instant capturedAt, String authorName, boolean mine, boolean seen, int priority,
    Integer durationMs) {
  public FeedItem(UUID id, UUID ownerId, String mediaKey, short mediaType, String caption,
      Instant createdAt, Instant capturedAt, String authorName, boolean mine, boolean seen, int priority) {
    this(id, ownerId, mediaKey, mediaType, caption, createdAt, capturedAt, authorName, mine, seen, priority, null);
  }
}
