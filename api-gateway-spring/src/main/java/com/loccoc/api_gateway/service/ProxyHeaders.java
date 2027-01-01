package com.loccoc.api_gateway.service;

import com.loccoc.api_gateway.dto.AuthenticatedUser;
import jakarta.servlet.http.HttpServletRequest;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import org.springframework.http.HttpHeaders;

/** Quyết định header nào được đi qua gateway, theo cả hai chiều. */
final class ProxyHeaders {

  /**
   * Header chỉ có ý nghĩa giữa hai đầu của một kết nối (hop-by-hop), cùng những header mà HttpClient
   * tự tính lại (host, content-length). Không được chuyển tiếp.
   */
  private static final Set<String> CONNECTION_HEADERS =
      Set.of(
          "connection",
          "keep-alive",
          "proxy-authenticate",
          "proxy-authorization",
          "proxy-connection",
          "te",
          "trailer",
          "transfer-encoding",
          "upgrade",
          "host",
          "content-length",
          "expect");

  /**
   * Header mà các service phía sau tin tưởng. Phải bỏ bản do client gửi lên, nếu không ai cũng có
   * thể tự nhận là admin; gateway sẽ tự gắn lại giá trị đúng.
   */
  private static final Set<String> TRUSTED_ONLY_HEADERS =
      Set.of(
          "x-service-token",
          "x-ai-actor",
          "x-ai-metadata",
          "x-user-id",
          "x-user-role",
          "x-user-roles",
          "forwarded",
          "x-real-ip",
          "x-request-id");

  /** Header do gateway tự đặt cho client; bỏ bản của service đích để không bị trùng. */
  private static final Set<String> GATEWAY_RESPONSE_HEADERS =
      Set.of("x-request-id", "x-content-type-options", "x-frame-options", "referrer-policy");

  /** Header duy nhất được giữ lại khi service đích báo lỗi. */
  private static final List<String> ERROR_RESPONSE_HEADERS =
      List.of("Retry-After", "WWW-Authenticate", "Allow", "Set-Cookie");

  private ProxyHeaders() {}

  /** Chép header an toàn của client sang request gửi đi, rồi gắn thông tin do gateway xác nhận. */
  static void copyRequestHeaders(HttpServletRequest request, HttpRequest.Builder target) {
    Set<String> connectionHeaders =
        connectionHeaders(Collections.list(request.getHeaders("connection")));
    for (String name : Collections.list(request.getHeaderNames())) {
      String lowerName = name.toLowerCase(Locale.ROOT);
      if (connectionHeaders.contains(lowerName)
          || TRUSTED_ONLY_HEADERS.contains(lowerName)
          || lowerName.startsWith("x-forwarded-")) {
        continue;
      }
      for (String value : Collections.list(request.getHeaders(name))) {
        target.header(name, value);
      }
    }

    target.header("x-request-id", String.valueOf(request.getAttribute("requestId")));
    if (request.getAttribute(AccountAuthorityService.AUTHENTICATED_USER_ATTR)
        instanceof AuthenticatedUser user) {
      target.header("x-user-id", user.userId());
      target.header("x-user-role", user.role());
    }
    target.header("x-forwarded-for", request.getRemoteAddr());
    target.header("x-real-ip", request.getRemoteAddr());
  }

  /** Lấy các header của service đích được phép trả về client. */
  static HttpHeaders fromUpstream(HttpResponse<?> upstream) {
    Set<String> connectionHeaders = connectionHeaders(upstream.headers().allValues("connection"));
    HttpHeaders headers = new HttpHeaders();
    upstream
        .headers()
        .map()
        .forEach(
            (name, values) -> {
              String lowerName = name.toLowerCase(Locale.ROOT);
              // CORS do gateway quyết định, không lấy theo service đích.
              if (!lowerName.startsWith("access-control-")
                  && !connectionHeaders.contains(lowerName)
                  && !GATEWAY_RESPONSE_HEADERS.contains(lowerName)) {
                headers.put(name, values);
              }
            });
    return headers;
  }

  /** Body lỗi được thay bằng JSON của gateway, nên bỏ Content-Type và các header mô tả body cũ. */
  static HttpHeaders forError(HttpHeaders upstreamHeaders) {
    HttpHeaders headers = new HttpHeaders();
    for (String name : ERROR_RESPONSE_HEADERS) {
      if (upstreamHeaders.containsHeader(name)) {
        headers.put(name, upstreamHeaders.get(name));
      }
    }
    return headers;
  }

  /** Danh sách cố định, cộng thêm những header được liệt kê bên trong chính header Connection. */
  private static Set<String> connectionHeaders(List<String> connectionValues) {
    Set<String> names = new HashSet<>(CONNECTION_HEADERS);
    for (String value : connectionValues) {
      for (String name : value.split(",")) {
        names.add(name.trim().toLowerCase(Locale.ROOT));
      }
    }
    return names;
  }
}
