package com.loccoc.post_service.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.UUID;

/**
 * Điều kiện tìm kiếm trong thư viện moment.
 *
 * @param query câu tìm kiếm, có thể chứa thời gian như "hôm qua" hay "tháng 2 năm 2024"
 * @param requireSemantic true = báo lỗi nếu không tìm được bằng AI, thay vì chỉ tìm theo chữ
 */
public record MomentSearch(
    @NotBlank @Size(max = 500) String query,
    @Min(1) @Max(50) Integer limit,
    UUID albumId,
    @Size(max = 120) String place,
    Instant dateFrom,
    Instant dateTo,
    Boolean requireSemantic) {

  private static final int DEFAULT_LIMIT = 20;

  /** Số kết quả tối đa, dùng giá trị mặc định nếu client không gửi. */
  public int size() {
    return limit == null ? DEFAULT_LIMIT : limit;
  }
}
