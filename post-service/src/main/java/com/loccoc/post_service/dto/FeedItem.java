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
    boolean canComment) {}
