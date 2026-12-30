package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.io.ByteArrayOutputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.http.HttpTimeoutException;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Base64;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import tools.jackson.databind.json.JsonMapper;

/** Gọi ai-service để chỉnh sửa ảnh (nhật ký viết tay, nhãn dán...). */
@Component
public class AiImageClient {

  /** Ảnh kết quả, trả thẳng về cho client. */
  public record Result(String imageBase64, String mimeType) {}

  private static final Logger LOG = LoggerFactory.getLogger(AiImageClient.class);

  private static final int MAX_OUTPUT_BYTES = 20 * 1024 * 1024;
  private static final int MAX_ERROR_BYTES = 4096;
  private static final int MIN_TOKEN_LENGTH = 32;
  private static final long TIMEOUT_SECONDS = 65;
  private static final Set<String> IMAGE_TYPES = Set.of("image/png", "image/jpeg", "image/webp");

  private final URI endpoint;
  private final String token;
  private final JsonMapper json = JsonMapper.builder().build();
  private final HttpClient client =
      HttpClient.newBuilder()
          .connectTimeout(Duration.ofSeconds(3))
          .followRedirects(HttpClient.Redirect.NEVER)
          .build();

  public AiImageClient(
      @Value("${post.ai-service-url:http://127.0.0.1:8087}") String url,
      @Value("${post.ai-token:}") String token) {
    this.endpoint = URI.create(url.replaceAll("/+$", "") + "/ai/images/enhance");
    this.token = token == null ? "" : token;
  }

  /** Kiểm tra cấu hình trước, để không ghi nhận một lượt gọi mà chắc chắn sẽ thất bại. */
  public void ensureConfigured() {
    if (token.length() < MIN_TOKEN_LENGTH) {
      LOG.warn("AI image enhancement token is missing or shorter than 32 characters");
      throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    }
  }

  public Result enhance(byte[] png, String filter, UUID requestId) {
    ensureConfigured();
    var output = new ByteArrayOutputStream();
    CompletableFuture<HttpResponse<Void>> future =
        client.sendAsync(
            buildRequest(png, filter, requestId),
            HttpResponse.BodyHandlers.ofByteArrayConsumer(
                chunk -> chunk.ifPresent(bytes -> appendBounded(output, bytes))));
    try {
      // Timeout của HttpRequest chỉ tính tới lúc nhận header; get(...) giới hạn cả thời gian nhận body.
      HttpResponse<Void> response = future.get(TIMEOUT_SECONDS, TimeUnit.SECONDS);
      return toResult(response, output.toByteArray(), requestId);
    } catch (TimeoutException e) {
      throw new AppException(ErrorCode.UPSTREAM_TIMEOUT);
    } catch (InterruptedException e) {
      Thread.currentThread().interrupt();
      throw new AppException(ErrorCode.UPSTREAM_UNAVAILABLE);
    } catch (ExecutionException e) {
      Throwable cause = e.getCause();
      if (cause instanceof HttpTimeoutException) {
        throw new AppException(ErrorCode.UPSTREAM_TIMEOUT);
      }
      LOG.warn(
          "AI image enhancement upstream connection failed requestId={} cause={}",
          requestId,
          cause == null ? "unknown" : cause.getClass().getSimpleName());
      throw new AppException(ErrorCode.UPSTREAM_UNAVAILABLE);
    } finally {
      if (!future.isDone()) {
        future.cancel(true);
      }
    }
  }

  private HttpRequest buildRequest(byte[] png, String filter, UUID requestId) {
    String boundary = "loccoc-" + UUID.randomUUID();
    return HttpRequest.newBuilder(endpoint)
        .timeout(Duration.ofSeconds(TIMEOUT_SECONDS))
        .header("Content-Type", "multipart/form-data; boundary=" + boundary)
        .header("x-service-token", token)
        .header("X-Request-Id", requestId.toString())
        .POST(HttpRequest.BodyPublishers.ofByteArray(multipartBody(boundary, png, filter)))
        .build();
  }

  /** HttpClient của Java không có sẵn multipart/form-data nên phải tự ghép theo chuẩn. */
  private static byte[] multipartBody(String boundary, byte[] png, String filter) {
    String beforeImage =
        "--" + boundary + "\r\n"
            + "Content-Disposition: form-data; name=\"filterId\"\r\n\r\n"
            + filter + "\r\n"
            + "--" + boundary + "\r\n"
            + "Content-Disposition: form-data; name=\"image\"; filename=\"photo.png\"\r\n"
            + "Content-Type: image/png\r\n\r\n";
    String afterImage = "\r\n--" + boundary + "--\r\n";

    var body = new ByteArrayOutputStream();
    body.writeBytes(beforeImage.getBytes(StandardCharsets.UTF_8));
    body.writeBytes(png);
    body.writeBytes(afterImage.getBytes(StandardCharsets.UTF_8));
    return body.toByteArray();
  }

  /** Dừng ngay khi dữ liệu nhận về vượt giới hạn, tránh làm đầy bộ nhớ. */
  private static void appendBounded(ByteArrayOutputStream output, byte[] bytes) {
    if (output.size() + bytes.length > MAX_OUTPUT_BYTES) {
      throw new AppException(ErrorCode.UPSTREAM_RESPONSE_TOO_LARGE);
    }
    output.writeBytes(bytes);
  }

  private Result toResult(HttpResponse<Void> response, byte[] body, UUID requestId) {
    int status = response.statusCode();
    if (status != 200) {
      LOG.warn(
          "AI image enhancement upstream rejected requestId={} status={} upstreamCode={}",
          requestId,
          status,
          extractSafeCode(body));
      // 401/403 ở đây là do token nội bộ sai, không phải lỗi của người dùng.
      boolean serviceTokenRejected = status == 401 || status == 403;
      throw new AppException(
          serviceTokenRejected ? ErrorCode.SERVICE_UNAVAILABLE : ErrorCode.fromHttpStatus(status));
    }
    // "image/png; charset=..." -> "image/png"
    String mimeType =
        response.headers().firstValue("Content-Type").orElse("").split(";", 2)[0].trim();
    if (!IMAGE_TYPES.contains(mimeType) || body.length == 0) {
      throw new AppException(ErrorCode.UPSTREAM_UNAVAILABLE);
    }
    return new Result(Base64.getEncoder().encodeToString(body), mimeType);
  }

  /** Chỉ ghi log mã lỗi có dạng quen thuộc, không ghi nguyên văn nội dung lạ từ bên ngoài. */
  private String extractSafeCode(byte[] body) {
    if (body.length == 0 || body.length > MAX_ERROR_BYTES) {
      return "UNKNOWN";
    }
    try {
      String code = json.readTree(body).path("code").asText("");
      return code.matches("[A-Z0-9_]{1,64}") ? code : "UNKNOWN";
    } catch (Exception e) {
      return "UNKNOWN";
    }
  }
}
