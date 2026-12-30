package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.util.UUID;

/** Nơi lưu file ảnh và video. Bản chạy thật là {@link S3PhotoStorage}. */
public interface PhotoStorage {

  int MAX_BYTES = 5 * 1024 * 1024;
  int MAX_VIDEO_BYTES = 15 * 1024 * 1024;

  record StoredVideo(byte[] bytes, String contentType) {}

  /**
   * Lưu ảnh PNG. File đã lưu không bao giờ bị ghi đè.
   *
   * @return true nếu file được tạo ở lần gọi này; false nếu đúng file đó đã có từ trước (gửi lại)
   */
  boolean save(UUID id, byte[] bytes, UUID ownerId, String caption);

  byte[] read(UUID id);

  void discard(UUID id);

  /** Giống {@link #save} nhưng dành cho video. */
  default boolean saveVideo(
      UUID id, byte[] bytes, String contentType, UUID ownerId, String caption) {
    return save(id, bytes, ownerId, caption);
  }

  default StoredVideo readVideo(UUID id) {
    byte[] bytes = read(id);
    if (bytes == null) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }
    return new StoredVideo(bytes, VideoDecoder.detectContentType(bytes));
  }

  default void discardVideo(UUID id) {
    discard(id);
  }
}
