package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Base64;
import java.util.UUID;

/** Con trỏ phân trang của thư viện cá nhân: vị trí bài cuối cùng của trang trước. */
record MomentCursor(Instant capturedAt, UUID id) {

  /** Trang đầu tiên: chưa có vị trí nào. */
  static final MomentCursor START = new MomentCursor(null, null);

  private static final int MAX_LENGTH = 256;

  static MomentCursor after(Post post) {
    return new MomentCursor(post.captured(), post.getId());
  }

  String encode() {
    String raw = capturedAt + "|" + id;
    return Base64.getUrlEncoder()
        .withoutPadding()
        .encodeToString(raw.getBytes(StandardCharsets.UTF_8));
  }

  static MomentCursor decode(String value) {
    if (value == null) {
      return START;
    }
    try {
      if (value.length() > MAX_LENGTH) {
        throw new IllegalArgumentException("Cursor too long");
      }
      String raw = new String(Base64.getUrlDecoder().decode(value), StandardCharsets.UTF_8);
      String[] parts = raw.split("\\|", -1);
      if (parts.length != 2) {
        throw new IllegalArgumentException("Invalid cursor");
      }
      return new MomentCursor(Instant.parse(parts[0]), UUID.fromString(parts[1]));
    } catch (RuntimeException e) {
      throw new AppException(ErrorCode.INVALID_PARAMETER);
    }
  }
}
