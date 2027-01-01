package com.loccoc.post_service.dto;

import java.time.Instant;
import java.util.UUID;

/**
 * Một bài trên bảng tin.
 *
 * @param mediaType 0 = ảnh, 1 = video
 * @param capturedAt thời điểm chụp; nếu không có thì bằng {@code createdAt}
 * @param mine bài của chính người xem
 * @param seen người xem đã xem bài này chưa
 * @param priority hiện luôn bằng 0, giữ lại để không đổi cấu trúc JSON mà client đang dùng
 * @param durationMs thời lượng video, null nếu là ảnh
 * @param canComment có mở bình luận không; chỉ bài chia sẻ với bạn bè mới có
 * @param commentCount tổng số bình luận mà mọi người xem được
 */
public record FeedItem(
    UUID id,
    UUID ownerId,
    String mediaKey,
    short mediaType,
    String caption,
    Instant createdAt,
    Instant capturedAt,
    String authorName,
    boolean mine,
    boolean seen,
    int priority,
    Integer durationMs,
    boolean canComment,
    long commentCount) {

  /** Trả về bản sao có số bình luận, vì số này được đếm ở một câu truy vấn riêng. */
  public FeedItem withCommentCount(long count) {
    return new FeedItem(
        id,
        ownerId,
        mediaKey,
        mediaType,
        caption,
        createdAt,
        capturedAt,
        authorName,
        mine,
        seen,
        priority,
        durationMs,
        canComment,
        count);
  }
}
