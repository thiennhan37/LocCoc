package com.loccoc.api_gateway.service;

import com.loccoc.api_gateway.configuration.GatewayProperties;
import com.loccoc.api_gateway.dto.ApiResponse;
import com.loccoc.api_gateway.exception.AppException;
import com.loccoc.api_gateway.exception.ErrorCode;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpTimeoutException;
import java.util.Set;
import java.util.concurrent.ScheduledExecutorService;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Service;

/**
 * Chuyển tiếp request tới service đích, dựa vào đoạn đầu của đường dẫn (/posts/... -> post-service).
 *
 * <p>Có hai cách trả kết quả:
 *
 * <ul>
 *   <li>Route thường: đọc trọn phản hồi vào bộ nhớ rồi mới trả về.
 *   <li>Route /ai: ảnh kết quả lớn nên vừa nhận vừa đẩy thẳng về client (streaming).
 * </ul>
 */
@Service
public class ProxyService {

  private static final Set<String> UPLOAD_IMAGE_TYPES =
      Set.of("image/jpeg", "image/png", "image/webp");

  private static final String AI_ENHANCE_PATH = "/ai/images/enhance";
  /** Ảnh tối đa 10 MB, cộng thêm 64 KB cho phần khung của multipart/form-data. */
  private static final int AI_MAX_REQUEST_BYTES = 10 * ProxyLimits.MB + 64 * 1024;
  private static final int AI_MAX_RESPONSE_BYTES = 20 * ProxyLimits.MB;
  private static final int AI_MAX_ERROR_BYTES = 64 * 1024;
  private static final long AI_TIMEOUT_MS = 65_000L;
  private static final int STREAM_BUFFER_BYTES = 8 * 1024;

  private final HttpClient client;
  private final GatewayProperties properties;
  private final ScheduledExecutorService scheduler;

  public ProxyService(
      HttpClient client, GatewayProperties properties, ScheduledExecutorService scheduler) {
    this.client = client;
    this.properties = properties;
    this.scheduler = scheduler;
  }

  public ResponseEntity<?> forward(HttpServletRequest request, HttpServletResponse response) {
    String serviceName = firstSegment(request.getRequestURI());
    URI origin = properties.routes().get(serviceName);
    if (origin == null) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }
    return serviceName.equals("ai")
        ? forwardAi(request, response, origin)
        : forwardBuffered(request, origin);
  }

  // ---------------------------------------------------------------------------------------------
  // Route thường
  // ---------------------------------------------------------------------------------------------

  private ResponseEntity<?> forwardBuffered(HttpServletRequest request, URI origin) {
    String method = request.getMethod();
    String path = request.getRequestURI();
    URI target = targetUri(origin, request);
    ProxyLimits limits = ProxyLimits.of(method, path, properties);
    try {
      if (GatewayPaths.isImageUpload(method, path)) {
        requireSupportedImage(request);
      }
      requireDeclaredLengthWithin(request, limits.maxRequestBytes());
      byte[] body = readRequestBody(request, limits.maxRequestBytes());

      HttpRequest.Builder upstreamRequest = newUpstreamRequest(request, target, body);
      try (var exchange =
          UpstreamExchange.open(client, scheduler, upstreamRequest, limits.timeoutMs())) {
        byte[] result = exchange.readBody(limits.maxResponseBytes());
        HttpHeaders headers = ProxyHeaders.fromUpstream(exchange.response());
        if (exchange.status() >= 400) {
          return errorResponse(exchange.status(), ProxyHeaders.forError(headers));
        }
        return new ResponseEntity<>(result, headers, HttpStatusCode.valueOf(exchange.status()));
      }
    } catch (InterruptedException | IOException e) {
      throw toAppException(e);
    }
  }

  private void requireSupportedImage(HttpServletRequest request) {
    // Body nén (Content-Encoding) bị từ chối vì dung lượng thật sau khi giải nén không kiểm soát được.
    if (!UPLOAD_IMAGE_TYPES.contains(String.valueOf(request.getContentType()))
        || request.getHeader("Content-Encoding") != null) {
      throw new AppException(ErrorCode.UNSUPPORTED_MEDIA_TYPE);
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Route /ai
  // ---------------------------------------------------------------------------------------------

  /** Trả về {@code null} khi phản hồi đã được ghi trực tiếp vào {@code response}. */
  private ResponseEntity<?> forwardAi(
      HttpServletRequest request, HttpServletResponse response, URI origin) {
    String path = request.getRequestURI();
    // /ai/internal chỉ dành cho các service gọi nhau, không mở ra ngoài.
    if (path.equals("/ai") || GatewayPaths.isUnder(path, "/ai/internal")) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }
    response.setHeader("Cache-Control", "no-store");
    boolean needsServiceToken = path.equals(AI_ENHANCE_PATH);
    if (needsServiceToken) {
      requireAiTokenConfigured();
    }
    URI target = targetUri(origin, request);
    try {
      requireDeclaredLengthWithin(request, AI_MAX_REQUEST_BYTES);
      boolean hasBody = !Set.of("GET", "HEAD").contains(request.getMethod());
      byte[] body = hasBody ? readRequestBody(request, AI_MAX_REQUEST_BYTES) : new byte[0];

      HttpRequest.Builder upstreamRequest = newUpstreamRequest(request, target, body);
      if (needsServiceToken) {
        upstreamRequest.header("x-service-token", properties.aiServiceToken());
      }
      try (var exchange =
          UpstreamExchange.open(client, scheduler, upstreamRequest, AI_TIMEOUT_MS)) {
        HttpHeaders headers = ProxyHeaders.fromUpstream(exchange.response());
        if (exchange.status() >= 400) {
          exchange.discardBody(AI_MAX_ERROR_BYTES);
          HttpHeaders errorHeaders = ProxyHeaders.forError(headers);
          errorHeaders.set("Cache-Control", "no-store");
          return errorResponse(exchange.status(), errorHeaders);
        }
        writeAiHeaders(exchange, headers, response);
        streamAiBody(exchange, response);
        return null;
      }
    } catch (InterruptedException | HttpTimeoutException e) {
      throw toAppException(e);
    } catch (IOException e) {
      // Đã gửi một phần ảnh cho client thì không thể đổi sang JSON báo lỗi được nữa.
      if (response.isCommitted()) {
        return null;
      }
      throw toAppException(e);
    }
  }

  private void requireAiTokenConfigured() {
    String token = properties.aiServiceToken();
    if (token == null || token.length() < GatewayProperties.MIN_TOKEN_LENGTH) {
      throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    }
  }

  private void writeAiHeaders(
      UpstreamExchange exchange, HttpHeaders headers, HttpServletResponse response) {
    long declaredLength =
        exchange.response().headers().firstValueAsLong("content-length").orElse(-1L);
    if (declaredLength > AI_MAX_RESPONSE_BYTES) {
      throw new AppException(ErrorCode.UPSTREAM_RESPONSE_TOO_LARGE);
    }
    response.setStatus(exchange.status());
    headers.forEach(
        (name, values) -> {
          if (!name.equalsIgnoreCase("cache-control")) {
            values.forEach(value -> response.addHeader(name, value));
          }
        });
    response.setHeader("Cache-Control", "no-store");
  }

  /**
   * Chép từng khối dữ liệu từ ai-service sang client.
   *
   * <p>"Committed" nghĩa là đã gửi header hoặc dữ liệu cho client. Trước thời điểm đó còn báo lỗi
   * bằng JSON được; sau đó chỉ còn cách ngắt giữa chừng.
   */
  private void streamAiBody(UpstreamExchange exchange, HttpServletResponse response)
      throws IOException {
    InputStream input = exchange.response().body();
    OutputStream output = response.getOutputStream();
    byte[] buffer = new byte[STREAM_BUFFER_BYTES];
    long total = 0;
    int read;
    while ((read = readChunk(exchange, input, buffer, response)) != -1) {
      total += read;
      if (total > AI_MAX_RESPONSE_BYTES) {
        if (!response.isCommitted()) {
          response.resetBuffer();
          throw new AppException(ErrorCode.UPSTREAM_RESPONSE_TOO_LARGE);
        }
        return;
      }
      try {
        output.write(buffer, 0, read);
        output.flush();
      } catch (IOException clientDisconnected) {
        // Client đã rời đi. Thoát ra để exchange được đóng, ai-service sẽ dừng xử lý ngay.
        return;
      }
    }
    requireAiNotExpired(exchange, response);
  }

  private int readChunk(
      UpstreamExchange exchange, InputStream input, byte[] buffer, HttpServletResponse response)
      throws IOException {
    try {
      return input.read(buffer);
    } catch (IOException e) {
      requireAiNotExpired(exchange, response);
      throw e;
    }
  }

  private void requireAiNotExpired(UpstreamExchange exchange, HttpServletResponse response) {
    if (exchange.expired() && !response.isCommitted()) {
      throw new AppException(ErrorCode.UPSTREAM_TIMEOUT);
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Phần dùng chung
  // ---------------------------------------------------------------------------------------------

  /** "/posts/feed" -> "posts". */
  private String firstSegment(String path) {
    String[] segments = path.split("/", 3);
    return segments.length > 1 ? segments[1] : "";
  }

  /**
   * Ghép đường dẫn của client vào sau địa chỉ service đã được kiểm tra lúc khởi động. Không bao giờ
   * coi đường dẫn đó là một URL hoàn chỉnh, để client không điều khiển được gateway gọi đi đâu.
   */
  private URI targetUri(URI origin, HttpServletRequest request) {
    String query = request.getQueryString() == null ? "" : "?" + request.getQueryString();
    return GatewayPaths.append(origin, request.getRequestURI() + query);
  }

  private HttpRequest.Builder newUpstreamRequest(
      HttpServletRequest request, URI target, byte[] body) {
    HttpRequest.Builder builder = HttpRequest.newBuilder(target);
    ProxyHeaders.copyRequestHeaders(request, builder);
    return builder.method(
        request.getMethod(),
        body.length == 0
            ? HttpRequest.BodyPublishers.noBody()
            : HttpRequest.BodyPublishers.ofByteArray(body));
  }

  /** Từ chối sớm theo Content-Length, khỏi mất công đọc một body chắc chắn quá lớn. */
  private void requireDeclaredLengthWithin(HttpServletRequest request, int maxBytes) {
    if (request.getContentLengthLong() > maxBytes) {
      throw new AppException(ErrorCode.REQUEST_TOO_LARGE);
    }
  }

  /** Content-Length có thể thiếu hoặc sai, nên vẫn phải đếm số byte thật sự đọc được. */
  private byte[] readRequestBody(HttpServletRequest request, int maxBytes) throws IOException {
    byte[] body = request.getInputStream().readNBytes(maxBytes + 1);
    if (body.length > maxBytes) {
      throw new AppException(ErrorCode.REQUEST_TOO_LARGE);
    }
    return body;
  }

  /** Giữ nguyên HTTP status, nhưng thay nội dung lỗi của service đích bằng khuôn lỗi chung. */
  private ResponseEntity<?> errorResponse(int status, HttpHeaders headers) {
    return new ResponseEntity<>(
        ApiResponse.error(ErrorCode.fromHttpStatus(status)),
        headers,
        HttpStatusCode.valueOf(status));
  }

  private AppException toAppException(Exception e) {
    if (e instanceof InterruptedException) {
      // Khôi phục cờ ngắt để thread pool biết thread này đang được yêu cầu dừng.
      Thread.currentThread().interrupt();
    }
    return new AppException(
        e instanceof HttpTimeoutException
            ? ErrorCode.UPSTREAM_TIMEOUT
            : ErrorCode.UPSTREAM_UNAVAILABLE);
  }
}
