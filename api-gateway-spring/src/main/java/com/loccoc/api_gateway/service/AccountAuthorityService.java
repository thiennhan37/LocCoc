package com.loccoc.api_gateway.service;

import com.loccoc.api_gateway.configuration.GatewayProperties;
import com.loccoc.api_gateway.dto.AuthenticatedUser;
import com.loccoc.api_gateway.exception.AppException;
import com.loccoc.api_gateway.exception.ErrorCode;
import jakarta.servlet.http.HttpServletRequest;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.Optional;
import java.util.Set;
import java.util.regex.Pattern;
import org.springframework.stereotype.Service;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Xác thực người dùng cho các route cần đăng nhập.
 *
 * <p>Gateway không tự giải mã JWT mà hỏi auth-service ở mỗi request. Nhờ vậy tài khoản vừa bị khóa
 * hoặc vừa đăng xuất sẽ mất quyền ngay, không phải chờ token hết hạn.
 */
@Service
public class AccountAuthorityService {

  /** Tên attribute chứa {@link AuthenticatedUser}, để ProxyService gửi danh tính đi tiếp. */
  public static final String AUTHENTICATED_USER_ATTR = "authenticatedUser";

  private static final Pattern BEARER_PATTERN = Pattern.compile("^Bearer \\S+$");
  private static final Duration ACCESS_CHECK_TIMEOUT = Duration.ofSeconds(5);

  /** Các endpoint POST phải gọi được khi chưa đăng nhập. */
  private static final Set<String> PUBLIC_POST_PATHS =
      Set.of(
          "/health/echo",
          "/auth/register",
          "/auth/verify-otp",
          "/auth/resend-otp",
          "/auth/login",
          "/auth/refresh",
          "/auth/social/google",
          "/auth/social/apple",
          "/auth/logout",
          "/auth/logout-all",
          "/payments/webhook/payos");

  private static final Set<String> PUBLIC_GET_PATHS = Set.of("/", "/health", "/health/error");

  private final HttpClient client;
  private final GatewayProperties properties;
  private final JsonMapper json = JsonMapper.builder().build();

  public AccountAuthorityService(HttpClient client, GatewayProperties properties) {
    this.client = client;
    this.properties = properties;
  }

  /**
   * Kiểm tra quyền truy cập của request.
   *
   * @return người dùng đã xác thực, hoặc rỗng nếu route là công khai
   * @throws AppException nếu token thiếu, không hợp lệ, hoặc auth-service không trả lời được
   */
  public Optional<AuthenticatedUser> verify(HttpServletRequest request) {
    String path = request.getRequestURI();
    if (GatewayPaths.isAmbiguous(path)) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }
    if (!properties.accountAccessEnabled() || isPublicRoute(request.getMethod(), path)) {
      return Optional.empty();
    }
    String authorization = request.getHeader("Authorization");
    if (authorization == null || !BEARER_PATTERN.matcher(authorization).matches()) {
      throw new AppException(ErrorCode.UNAUTHENTICATED);
    }
    HttpResponse<byte[]> response = askAuthService(authorization);
    requireAccepted(response.statusCode());
    AuthenticatedUser user = parseUser(response.body());
    request.setAttribute(AUTHENTICATED_USER_ATTR, user);
    return Optional.of(user);
  }

  /** Route công khai với gateway; service đích vẫn có thể tự kiểm tra quyền. */
  public boolean isPublicRoute(String method, String rawPath) {
    String path = GatewayPaths.stripTrailingSlash(rawPath);
    // post-service tự xác thực token của từng request; ai-service được bảo vệ bằng token nội bộ.
    if (GatewayPaths.isUnder(path, "/posts") || GatewayPaths.isUnder(path, "/ai")) {
      return true;
    }
    return switch (method) {
      case "GET" -> PUBLIC_GET_PATHS.contains(path) || GatewayPaths.isChatGif(method, path);
      case "POST" -> PUBLIC_POST_PATHS.contains(path);
      default -> false;
    };
  }

  private HttpResponse<byte[]> askAuthService(String authorization) {
    URI target = GatewayPaths.append(properties.routes().get("auth"), "/internal/access");
    HttpRequest accessRequest =
        HttpRequest.newBuilder(target)
            .timeout(ACCESS_CHECK_TIMEOUT)
            .header("Authorization", authorization)
            .header("x-service-token", properties.internalServiceToken())
            .header("Content-Type", "application/json")
            .GET()
            .build();
    try {
      return client.send(accessRequest, HttpResponse.BodyHandlers.ofByteArray());
    } catch (InterruptedException e) {
      Thread.currentThread().interrupt();
      throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    } catch (IOException e) {
      throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    }
  }

  private void requireAccepted(int status) {
    boolean success = status >= 200 && status < 300;
    if (success) {
      return;
    }
    throw new AppException(
        switch (status) {
          case 401 -> ErrorCode.UNAUTHENTICATED;
          case 403 -> ErrorCode.ACCESS_DENIED;
          case 404 -> ErrorCode.ROUTE_NOT_FOUND;
          default -> ErrorCode.SERVICE_UNAVAILABLE;
        });
  }

  /** Dữ liệu trả về sai định dạng thì từ chối luôn, không đoán danh tính người dùng. */
  private AuthenticatedUser parseUser(byte[] body) {
    try {
      JsonNode user = json.readTree(body).path("user");
      return new AuthenticatedUser(requireText(user, "userId"), requireText(user, "role"));
    } catch (Exception e) {
      throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    }
  }

  private String requireText(JsonNode parent, String field) {
    JsonNode node = parent.get(field);
    if (node == null || !node.isString() || node.asText().isBlank()) {
      throw new IllegalArgumentException("Invalid access response");
    }
    return node.asText();
  }
}
