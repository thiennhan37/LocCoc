package com.loccoc.api_gateway.filter;

import com.loccoc.api_gateway.service.GatewayPaths;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.UUID;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/** Bước đầu tiên của mọi request: gắn mã theo dõi, header bảo mật và chặn đường dẫn mập mờ. */
@Component("gatewayRequestContextFilter")
public class RequestContextFilter extends OncePerRequestFilter {

  private static final String REQUEST_ID_HEADER = "x-request-id";

  // Filter chạy trước Spring MVC nên GlobalExceptionHandler không can thiệp được: phải tự viết JSON.
  private static final String NOT_FOUND_BODY =
      "{\"code\":1100,\"message\":\"Requested resource not found\",\"result\":null}";

  @Override
  protected void doFilterInternal(
      HttpServletRequest request, HttpServletResponse response, FilterChain chain)
      throws ServletException, IOException {
    String requestId = resolveRequestId(request);
    request.setAttribute("requestId", requestId);
    response.setHeader(REQUEST_ID_HEADER, requestId);
    addSecurityHeaders(response);

    if (GatewayPaths.isAmbiguous(request.getRequestURI())) {
      response.setStatus(HttpServletResponse.SC_NOT_FOUND);
      response.setContentType("application/json");
      response.getWriter().write(NOT_FOUND_BODY);
      return;
    }
    chain.doFilter(request, response);
  }

  /** Dùng lại id của client nếu nó an toàn để ghi log, ngược lại tạo id mới. */
  private String resolveRequestId(HttpServletRequest request) {
    String clientId = request.getHeader(REQUEST_ID_HEADER);
    boolean usable = clientId != null && clientId.matches("[a-zA-Z0-9_-]{1,100}");
    return usable ? clientId : UUID.randomUUID().toString();
  }

  private void addSecurityHeaders(HttpServletResponse response) {
    response.setHeader("X-Content-Type-Options", "nosniff");
    response.setHeader("X-Frame-Options", "DENY");
    response.setHeader("Referrer-Policy", "no-referrer");
    response.setHeader("X-Permitted-Cross-Domain-Policies", "none");
    response.setHeader("X-Download-Options", "noopen");
  }
}
