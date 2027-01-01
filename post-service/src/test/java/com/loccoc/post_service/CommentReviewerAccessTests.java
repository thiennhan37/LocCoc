package com.loccoc.post_service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.service.CommentReviewerAccess;
import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import static org.assertj.core.api.Assertions.*;

class CommentReviewerAccessTests {
  @Test void onlyAdminFromAuthorityCanReview() throws Exception {
    String internal = UUID.randomUUID().toString();
    UUID reviewer = UUID.randomUUID();
    var server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
    server.createContext("/internal/access", exchange -> {
      var headers = exchange.getRequestHeaders();
      String role = "Bearer reviewer".equals(headers.getFirst("Authorization")) ? "admin" : "user";
      byte[] body = ("{\"user\":{\"userId\":\"" + reviewer + "\",\"role\":\"" + role + "\"}}")
          .getBytes(StandardCharsets.UTF_8);
      exchange.getResponseHeaders().set("Content-Type", "application/json");
      exchange.sendResponseHeaders(internal.equals(headers.getFirst("x-service-token")) ? 200 : 401, body.length);
      try (var output = exchange.getResponseBody()) { output.write(body); }
    });
    server.start();
    try {
      var access = new CommentReviewerAccess("http://127.0.0.1:" + server.getAddress().getPort(), internal);
      assertThat(access.requireAdmin("Bearer reviewer")).isEqualTo(reviewer);
      assertThatThrownBy(() -> access.requireAdmin("Bearer viewer")).isInstanceOf(AppException.class);
      assertThatThrownBy(() -> access.requireAdmin(null)).isInstanceOf(AppException.class);
    } finally { server.stop(0); }
  }
}
