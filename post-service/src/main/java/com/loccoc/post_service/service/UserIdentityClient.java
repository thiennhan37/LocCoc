package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import tools.jackson.databind.json.JsonMapper;

/**
 * Hỏi user-service xem token thuộc về ai.
 *
 * <p>post-service không tự giải mã JWT: user-service vừa kiểm tra chữ ký, vừa biết tài khoản còn hoạt
 * động và phiên đăng nhập còn hiệu lực hay không.
 */
@Component
public class UserIdentityClient {

  private static final int MAX_TOKEN_CHARS = 16_384;
  private static final int MAX_RESPONSE_CHARS = 65_536;

  private final URI endpoint;
  private final JsonMapper json = JsonMapper.builder().build();
  private final HttpClient http =
      HttpClient.newBuilder()
          .connectTimeout(Duration.ofSeconds(3))
          .followRedirects(HttpClient.Redirect.NEVER)
          .build();

  public UserIdentityClient(@Value("${post.user-service-url:http://127.0.0.1:8081}") String url) {
    endpoint = URI.create(url.replaceAll("/+$", "") + "/users/me");
  }

  /** Trả về id của người dùng, hoặc báo lỗi nếu token không hợp lệ. */
  public UUID resolve(String authorization) {
    if (authorization == null
        || authorization.length() > MAX_TOKEN_CHARS
        || !authorization.matches("(?i)Bearer [^\\s,]+")) {
      throw new AppException(ErrorCode.UNAUTHENTICATED);
    }
    try {
      var request =
          HttpRequest.newBuilder(endpoint)
              .timeout(Duration.ofSeconds(5))
              .header("Authorization", authorization)
              .GET()
              .build();
      var response = http.send(request, HttpResponse.BodyHandlers.ofString());
      requireSuccess(response);
      return UUID.fromString(json.readTree(response.body()).path("id").asText());
    } catch (AppException e) {
      throw e;
    } catch (InterruptedException e) {
      Thread.currentThread().interrupt();
      throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    } catch (Exception e) {
      throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    }
  }

  private void requireSuccess(HttpResponse<String> response) {
    switch (response.statusCode()) {
      case 200 -> {
        if (response.body().length() > MAX_RESPONSE_CHARS) {
          throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
        }
      }
      // 404: token hợp lệ nhưng tài khoản không còn tồn tại.
      case 401, 404 -> throw new AppException(ErrorCode.UNAUTHENTICATED);
      case 403 -> throw new AppException(ErrorCode.ACCESS_DENIED);
      default -> throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    }
  }
}
