package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.*;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;
import tools.jackson.databind.JsonNode;

@Component
public class CommentReviewerAccess {
  private final RestClient auth;
  private final String secret;

  public CommentReviewerAccess(@Value("${AUTH_SERVICE_URL:http://127.0.0.1:8000}") String url,
      @Value("${INTERNAL_SERVICE_TOKEN:}") String secret) {
    var factory = new SimpleClientHttpRequestFactory();
    factory.setConnectTimeout(2000);
    factory.setReadTimeout(3000);
    auth = RestClient.builder().baseUrl(url).requestFactory(factory).build();
    this.secret = secret;
  }

  public UUID requireAdmin(String authorization) {
    if (authorization == null || !authorization.startsWith("Bearer ")) throw new AppException(ErrorCode.UNAUTHENTICATED);
    if (secret.length() < 32) throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    try {
      var result = auth.get().uri("/internal/access").header("Authorization", authorization)
          .header("x-service-token", secret).retrieve().body(JsonNode.class);
      var user = result.path("user");
      if (!"admin".equals(user.path("role").asText())) throw new AppException(ErrorCode.ACCESS_DENIED);
      return UUID.fromString(user.path("userId").asText());
    } catch (RestClientResponseException e) {
      throw new AppException(switch (e.getStatusCode().value()) {
        case 401 -> ErrorCode.UNAUTHENTICATED;
        case 403 -> ErrorCode.ACCESS_DENIED;
        default -> ErrorCode.SERVICE_UNAVAILABLE;
      });
    } catch (AppException e) { throw e; }
    catch (RuntimeException e) { throw new AppException(ErrorCode.SERVICE_UNAVAILABLE); }
  }
}
