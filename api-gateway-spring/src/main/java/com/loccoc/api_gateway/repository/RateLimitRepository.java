package com.loccoc.api_gateway.repository;

import com.loccoc.api_gateway.dto.RateLimitDecision;

/** Nơi lưu bộ đếm request. */
public interface RateLimitRepository {

  /**
   * Ghi nhận thêm một request và cho biết nó có vượt giới hạn hay không.
   *
   * @param key đối tượng bị giới hạn, thường là IP kèm tên chức năng
   * @param limit số request tối đa trong một cửa sổ
   * @param ttlMs độ dài cửa sổ
   */
  RateLimitDecision consume(String key, int limit, long ttlMs);

  /**
   * Giống trên, nhưng khi vượt giới hạn thì khóa thêm {@code blockDurationMs}. Bản mặc định không hỗ
   * trợ khóa mà chỉ đếm bình thường.
   */
  default RateLimitDecision consume(String key, int limit, long ttlMs, long blockDurationMs) {
    return consume(key, limit, ttlMs);
  }
}
