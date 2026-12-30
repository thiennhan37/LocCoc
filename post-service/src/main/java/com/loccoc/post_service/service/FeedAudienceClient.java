package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Hỏi user-service: người đang gọi là ai và được xem bài của những ai.
 *
 * <p>Luôn hỏi lại ở mỗi request, nên hủy kết bạn hoặc chặn có hiệu lực ngay lập tức.
 */
@Component
public class FeedAudienceClient {

  public record Author(UUID id, String username, String displayName) {}

  /**
   * @param viewerId người đang xem
   * @param authors những người mà người xem được thấy bài, gồm cả chính mình
   */
  public record Audience(UUID viewerId, Map<UUID, Author> authors) {}

  private static final int MAX_RESPONSE_CHARS = 4 * 1024 * 1024;
  /** 10.000 bạn bè cộng với chính người xem. */
  private static final int MAX_AUTHORS = 10_001;

  private final URI endpoint;
  private final JsonMapper json = JsonMapper.builder().build();
  private final HttpClient http =
      HttpClient.newBuilder()
          .connectTimeout(Duration.ofSeconds(3))
          .followRedirects(HttpClient.Redirect.NEVER)
          .build();

  public FeedAudienceClient(@Value("${post.user-service-url:http://127.0.0.1:8081}") String url) {
    endpoint = URI.create(url.replaceAll("/+$", "") + "/users/me/feed-audience");
  }

  public Audience resolve(String authorization) {
    if (authorization == null || !authorization.matches("Bearer \\S+")) {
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
      return parse(json.readTree(response.body()));
    } catch (AppException e) {
      throw e;
    } catch (InterruptedException e) {
      Thread.currentThread().interrupt();
      throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    } catch (Exception e) {
      // Mất kết nối hoặc dữ liệu sai định dạng: từ chối, không đoán quyền xem.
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
      case 401 -> throw new AppException(ErrorCode.UNAUTHENTICATED);
      case 403 -> throw new AppException(ErrorCode.ACCESS_DENIED);
      default -> throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    }
  }

  private Audience parse(JsonNode body) {
    UUID viewer = UUID.fromString(body.path("viewerId").asText());
    JsonNode items = body.path("authors");
    if (!items.isArray() || items.size() > MAX_AUTHORS) {
      throw new IllegalArgumentException("Invalid audience");
    }
    var authors = new HashMap<UUID, Author>();
    for (JsonNode item : items) {
      UUID id = UUID.fromString(item.path("id").asText());
      JsonNode name = item.path("displayName");
      String displayName = name.isNull() ? null : name.asText();
      authors.put(id, new Author(id, item.path("username").asText(), displayName));
    }
    if (!authors.containsKey(viewer)) {
      throw new IllegalArgumentException("Audience must include the viewer");
    }
    return new Audience(viewer, Map.copyOf(authors));
  }
}
