package com.loccoc.api_gateway.service;

import com.loccoc.api_gateway.configuration.GatewayProperties;
import com.loccoc.api_gateway.dto.RateLimitDecision;
import com.loccoc.api_gateway.exception.AppException;
import com.loccoc.api_gateway.exception.ErrorCode;
import com.loccoc.api_gateway.repository.RateLimitRepository;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.stereotype.Service;

/**
 * Giới hạn số request theo IP.
 *
 * <p>IP lấy từ kết nối thật ({@code getRemoteAddr}), không đọc header X-Forwarded-For vì client có
 * thể tự giả mạo header đó để né giới hạn.
 */
@Service
public class RateLimitService {

  private static final long ONE_MINUTE_MS = 60_000L;
  private static final long NO_BLOCK = 0L;

  private static final int MOMENT_SEARCH_PER_MINUTE = 30;
  private static final int IMAGE_UPLOAD_PER_MINUTE = 10;
  private static final int ECHO_PER_MINUTE = 2;

  private final RateLimitRepository repository;
  private final GatewayProperties properties;

  public RateLimitService(RateLimitRepository repository, GatewayProperties properties) {
    this.repository = repository;
    this.properties = properties;
  }

  /** Giới hạn chung, áp dụng cho mọi request. */
  public void checkGlobal(HttpServletRequest request, HttpServletResponse response) {
    consumeOrThrow(
        request.getRemoteAddr(),
        properties.rateLimitMax(),
        properties.rateLimitTtlMs(),
        NO_BLOCK,
        response);
  }

  /** Giới hạn chặt hơn cho các chức năng tốn tài nguyên: AI, tìm kiếm moment, upload ảnh. */
  public void checkRoute(HttpServletRequest request, HttpServletResponse response) {
    String method = request.getMethod();
    String path = request.getRequestURI();
    String ip = request.getRemoteAddr();

    if (GatewayPaths.isUnder(path, "/ai")) {
      response.setHeader("Cache-Control", "no-store");
      long windowMs = properties.aiRateLimitWindowMs();
      // Vượt giới hạn AI thì bị khóa thêm trọn một cửa sổ.
      consumeOrThrow("ai:" + ip, properties.aiRateLimitMax(), windowMs, windowMs, response);
    } else if (GatewayPaths.isMomentSearch(method, path)) {
      consumeOrThrow(
          "moment-search:" + ip, MOMENT_SEARCH_PER_MINUTE, ONE_MINUTE_MS, NO_BLOCK, response);
    } else if (GatewayPaths.isImageUpload(method, path)) {
      consumeOrThrow("media:" + ip, IMAGE_UPLOAD_PER_MINUTE, ONE_MINUTE_MS, NO_BLOCK, response);
    }
  }

  /** Giới hạn cho endpoint thử nghiệm /health/echo. */
  public void checkEcho(HttpServletRequest request, HttpServletResponse response) {
    checkGlobal(request, response);
    consumeOrThrow(
        "health-echo:" + request.getRemoteAddr(),
        ECHO_PER_MINUTE,
        ONE_MINUTE_MS,
        NO_BLOCK,
        response);
  }

  private void consumeOrThrow(
      String key, int limit, long ttlMs, long blockDurationMs, HttpServletResponse response) {
    RateLimitDecision decision = consume(key, limit, ttlMs, blockDurationMs);
    if (!decision.allowed()) {
      response.setHeader("Retry-After", String.valueOf(decision.retryAfterSeconds()));
      throw new AppException(ErrorCode.TOO_MANY_REQUESTS);
    }
  }

  private RateLimitDecision consume(String key, int limit, long ttlMs, long blockDurationMs) {
    try {
      return blockDurationMs > 0
          ? repository.consume(key, limit, ttlMs, blockDurationMs)
          : repository.consume(key, limit, ttlMs);
    } catch (RuntimeException e) {
      // Redis hỏng thì từ chối request, không cho đi qua mà không có giới hạn nào.
      throw new AppException(ErrorCode.RATE_LIMITER_UNAVAILABLE);
    }
  }
}
