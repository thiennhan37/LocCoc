package com.loccoc.api_gateway.controller;

import com.loccoc.api_gateway.exception.AppException;
import com.loccoc.api_gateway.exception.ErrorCode;
import com.loccoc.api_gateway.service.RateLimitService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/** Các endpoint do chính gateway xử lý, dùng để kiểm tra gateway còn sống và trả lỗi đúng dạng. */
@RestController
public class HealthController {

  private final RateLimitService limiter;
  private final JsonMapper json = JsonMapper.builder().build();

  public HealthController(RateLimitService limiter) {
    this.limiter = limiter;
  }

  /** Không đụng tới Redis, nên vẫn trả "ok" kể cả khi Redis hỏng. */
  @GetMapping({"/", "/health"})
  public Map<String, String> health() {
    return Map.of("status", "ok", "service", "api-gateway-spring");
  }

  /** Trả lại đúng giá trị đã gửi. Body bắt buộc có dạng {@code {"value": "chuỗi"}}. */
  @PostMapping("/health/echo")
  public ResponseEntity<Map<String, String>> echo(
      @RequestBody(required = false) byte[] rawBody,
      HttpServletRequest request,
      HttpServletResponse response) {
    limiter.checkEcho(request, response);
    return ResponseEntity.status(HttpStatus.CREATED)
        .body(Map.of("value", readEchoValue(rawBody)));
  }

  /** Cố tình gây lỗi để kiểm tra gateway không làm lộ stack trace ra ngoài. */
  @GetMapping("/health/error")
  public ResponseEntity<Void> error(HttpServletRequest request, HttpServletResponse response) {
    limiter.checkGlobal(request, response);
    throw new IllegalStateException("simulated failure");
  }

  private String readEchoValue(byte[] rawBody) {
    if (rawBody == null || rawBody.length == 0) {
      throw new AppException(ErrorCode.VALIDATION_FAILED);
    }
    JsonNode body;
    try {
      body = json.readTree(rawBody);
    } catch (Exception e) {
      throw new AppException(ErrorCode.INVALID_PARAMETER);
    }
    // Chỉ chấp nhận object có đúng một trường "value"; thừa trường khác cũng bị từ chối.
    boolean hasSingleField = body != null && body.isObject() && body.size() == 1;
    JsonNode value = hasSingleField ? body.get("value") : null;
    if (value == null || !value.isString()) {
      throw new AppException(ErrorCode.VALIDATION_FAILED);
    }
    return value.asText();
  }
}
