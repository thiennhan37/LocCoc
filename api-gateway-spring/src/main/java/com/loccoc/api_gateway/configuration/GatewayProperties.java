package com.loccoc.api_gateway.configuration;

import java.net.URI;
import java.util.Map;
import java.util.Set;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * Toàn bộ cấu hình có tiền tố {@code gateway.*} trong application.properties.
 *
 * <p>Mọi giá trị được kiểm tra ngay lúc khởi động: cấu hình sai thì ứng dụng dừng luôn, thay vì chạy
 * lên rồi mới lỗi khi có request.
 *
 * @param routes tên service (đoạn đầu của URL) -> địa chỉ gốc của service đó
 * @param rateLimitTtlMs độ dài cửa sổ đếm request chung
 * @param rateLimitMax số request tối đa của một IP trong một cửa sổ
 * @param aiRateLimitMax số request tối đa tới /ai trong một cửa sổ
 * @param aiRateLimitWindowMs độ dài cửa sổ của /ai, đồng thời là thời gian bị khóa khi vượt mức
 * @param aiServiceToken token nội bộ gateway dùng để gọi ai-service (để trống = tắt tính năng)
 * @param accountAccessEnabled có bắt buộc xác thực tài khoản qua auth-service hay không
 * @param internalServiceToken token nội bộ gateway dùng để gọi auth-service
 * @param connectTimeoutMs thời gian chờ tối đa khi mở kết nối tới service đích
 * @param requestTimeoutMs thời gian chờ mặc định cho cả request
 * @param maxBodyBytes kích thước body mặc định tối đa (cả chiều đi lẫn chiều về)
 * @param corsOrigins các origin của web được phép gọi gateway
 */
@ConfigurationProperties("gateway")
public record GatewayProperties(
    Map<String, URI> routes,
    long rateLimitTtlMs,
    int rateLimitMax,
    @DefaultValue("5") int aiRateLimitMax,
    @DefaultValue("60000") long aiRateLimitWindowMs,
    @DefaultValue("") String aiServiceToken,
    @DefaultValue("true") boolean accountAccessEnabled,
    @DefaultValue("") String internalServiceToken,
    long connectTimeoutMs,
    long requestTimeoutMs,
    int maxBodyBytes,
    String[] corsOrigins) {

  /** Các service bắt buộc phải khai báo địa chỉ. */
  public static final Set<String> REQUIRED_ROUTES =
      Set.of(
          "auth",
          "users",
          "notifications",
          "posts",
          "moments",
          "chat",
          "ai",
          "admin",
          "payments",
          "subscriptions");

  /** Độ dài tối thiểu của token nội bộ, để không ai đặt token quá dễ đoán. */
  public static final int MIN_TOKEN_LENGTH = 32;

  public GatewayProperties {
    // maxBodyBytes không được bằng MAX_VALUE vì lúc đọc body ta cần đọc thử (giới hạn + 1) byte.
    if (rateLimitTtlMs < 1
        || rateLimitMax < 1
        || aiRateLimitMax < 1
        || aiRateLimitWindowMs < 1
        || connectTimeoutMs < 1
        || requestTimeoutMs < 1
        || maxBodyBytes < 1
        || maxBodyBytes == Integer.MAX_VALUE) {
      throw new IllegalArgumentException("Gateway limits must be positive");
    }
    if (routes == null || !routes.keySet().containsAll(REQUIRED_ROUTES)) {
      throw new IllegalArgumentException("Missing service routes");
    }
    routes.values().forEach(GatewayProperties::validateHttpOrigin);
    normalizeCorsOrigins(corsOrigins);

    aiServiceToken = aiServiceToken == null ? "" : aiServiceToken;
    if (!aiServiceToken.isEmpty() && aiServiceToken.length() < MIN_TOKEN_LENGTH) {
      throw new IllegalArgumentException(
          "AI_SERVICE_TOKEN must be empty or at least 32 characters");
    }
    internalServiceToken = internalServiceToken == null ? "" : internalServiceToken;
    if (accountAccessEnabled && internalServiceToken.length() < MIN_TOKEN_LENGTH) {
      throw new IllegalArgumentException(
          "INTERNAL_SERVICE_TOKEN must be at least 32 characters when account access is enabled");
    }
  }

  /** Cắt khoảng trắng và kiểm tra từng origin; giá trị đã cắt được ghi lại vào chính mảng này. */
  private static void normalizeCorsOrigins(String[] origins) {
    if (origins == null || origins.length == 0) {
      throw new IllegalArgumentException("CORS_ORIGINS must not be empty");
    }
    for (int i = 0; i < origins.length; i++) {
      String origin = origins[i] == null ? "" : origins[i].trim();
      // Gateway cho phép gửi kèm cookie (allowCredentials) nên tuyệt đối không được dùng "*".
      if (origin.isEmpty() || origin.equals("*") || origin.endsWith("/")) {
        throw new IllegalArgumentException(
            "CORS_ORIGINS must contain explicit HTTP(S) origins without wildcard or trailing slash");
      }
      try {
        validateHttpOrigin(URI.create(origin));
      } catch (IllegalArgumentException e) {
        throw new IllegalArgumentException("CORS_ORIGINS must contain explicit HTTP(S) origins", e);
      }
      origins[i] = origin;
    }
  }

  /** Origin hợp lệ chỉ gồm scheme + host + port, không kèm path, query, fragment hay user. */
  private static void validateHttpOrigin(URI uri) {
    if (uri == null
        || !Set.of("http", "https").contains(uri.getScheme())
        || uri.getHost() == null
        || uri.getRawQuery() != null
        || uri.getRawFragment() != null
        || uri.getUserInfo() != null
        || !(uri.getPath().isEmpty() || uri.getPath().equals("/"))) {
      throw new IllegalArgumentException("Service URL must be an HTTP origin");
    }
  }
}
