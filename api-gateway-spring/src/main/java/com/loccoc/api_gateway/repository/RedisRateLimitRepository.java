package com.loccoc.api_gateway.repository;

import com.loccoc.api_gateway.dto.RateLimitDecision;
import java.util.List;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.stereotype.Repository;

/** Bộ đếm lưu trên Redis, nhờ vậy nhiều instance gateway dùng chung một giới hạn. */
@Repository
public class RedisRateLimitRepository implements RateLimitRepository {

  /** Giá trị script trả về khi request được phép đi tiếp. */
  private static final long ALLOWED = -1;

  /**
   * Redis chạy trọn script như một thao tác duy nhất, nên hai request đồng thời không thể cùng lách
   * qua giới hạn.
   *
   * <ul>
   *   <li>KEYS[1]: bộ đếm, KEYS[2]: cờ đang bị khóa
   *   <li>ARGV[1]: giới hạn, ARGV[2]: độ dài cửa sổ (ms), ARGV[3]: thời gian khóa (ms, 0 = không khóa)
   *   <li>Trả về -1 nếu cho phép, ngược lại là số mili giây còn phải chờ
   * </ul>
   */
  private static final DefaultRedisScript<Long> CONSUME_SCRIPT =
      new DefaultRedisScript<>(
          """
          -- Đang bị khóa: từ chối ngay, không đếm thêm.
          local blockTtl = redis.call('PTTL', KEYS[2])
          if blockTtl > 0 then return blockTtl end

          -- Request đầu tiên của cửa sổ đặt thời hạn cho bộ đếm.
          local count = redis.call('INCR', KEYS[1])
          if count == 1 then redis.call('PEXPIRE', KEYS[1], ARGV[2]) end

          if count > tonumber(ARGV[1]) then
            if tonumber(ARGV[3]) > 0 then
              if redis.call('EXISTS', KEYS[2]) == 0 then
                redis.call('SET', KEYS[2], 1, 'PX', ARGV[3])
              end
              return redis.call('PTTL', KEYS[2])
            end
            return redis.call('PTTL', KEYS[1])
          end
          return -1
          """,
          Long.class);

  private final StringRedisTemplate redis;

  public RedisRateLimitRepository(StringRedisTemplate redis) {
    this.redis = redis;
  }

  @Override
  public RateLimitDecision consume(String key, int limit, long ttlMs) {
    return consume(key, limit, ttlMs, 0L);
  }

  @Override
  public RateLimitDecision consume(String key, int limit, long ttlMs, long blockDurationMs) {
    String counterKey = "gateway:rate:" + key;
    String blockKey = counterKey + ":block";
    Long waitMs =
        redis.execute(
            CONSUME_SCRIPT,
            List.of(counterKey, blockKey),
            String.valueOf(limit),
            String.valueOf(ttlMs),
            String.valueOf(Math.max(0L, blockDurationMs)));
    if (waitMs == null) {
      throw new IllegalStateException("No Redis quota result");
    }
    // Làm tròn lên thành giây và ít nhất 1 giây, vì header Retry-After tính bằng giây.
    long retryAfterSeconds = Math.max(1, (waitMs + 999) / 1000);
    return new RateLimitDecision(waitMs == ALLOWED, retryAfterSeconds);
  }
}
