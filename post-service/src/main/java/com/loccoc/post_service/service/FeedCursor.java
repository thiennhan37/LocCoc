package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.UUID;

/**
 * Con trỏ phân trang của bảng tin: "lấy tiếp từ sau bài này".
 *
 * @param snapshot thời điểm mở trang đầu tiên
 * @param capturedAt mốc thời gian dùng để sắp xếp của bài cuối trang trước
 * @param id id của bài đó, để phân định khi hai bài trùng thời gian
 */
public record FeedCursor(Instant snapshot, Instant capturedAt, UUID id) {

  /** Đổi giá trị này khi thay đổi cấu trúc, để con trỏ cũ bị từ chối thay vì bị hiểu sai. */
  private static final String VERSION = "time-v2";

  private static final int MAX_LENGTH = 400;
  private static final Duration MAX_AGE = Duration.ofHours(1);

  /** Mã hóa thành chuỗi an toàn để đặt trên URL. */
  public String encode() {
    String raw = VERSION + "|" + snapshot + "|" + capturedAt + "|" + id;
    return Base64.getUrlEncoder()
        .withoutPadding()
        .encodeToString(raw.getBytes(StandardCharsets.UTF_8));
  }

  /** Client có thể gửi lên bất cứ thứ gì, nên mọi sai lệch đều trả về INVALID_PARAMETER. */
  public static FeedCursor decode(String value, Instant now) {
    try {
      if (value.length() > MAX_LENGTH) {
        throw new IllegalArgumentException("Cursor too long");
      }
      String raw = new String(Base64.getUrlDecoder().decode(value), StandardCharsets.UTF_8);
      String[] fields = raw.split("\\|", -1);
      if (fields.length != 4 || !VERSION.equals(fields[0])) {
        throw new IllegalArgumentException("Unsupported cursor");
      }
      var cursor =
          new FeedCursor(
              Instant.parse(fields[1]), Instant.parse(fields[2]), UUID.fromString(fields[3]));
      if (cursor.snapshot.isAfter(now) || cursor.snapshot.isBefore(now.minus(MAX_AGE))) {
        throw new IllegalArgumentException("Cursor expired");
      }
      return cursor;
    } catch (RuntimeException e) {
      throw new AppException(ErrorCode.INVALID_PARAMETER);
    }
  }
}
