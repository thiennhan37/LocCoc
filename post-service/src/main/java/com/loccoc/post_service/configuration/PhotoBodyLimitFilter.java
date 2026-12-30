package com.loccoc.post_service.configuration;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.Set;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Chặn body quá lớn trước khi Spring phân tích JSON, để request khổng lồ không làm cạn bộ nhớ.
 *
 * <p>Mỗi endpoint có một giới hạn riêng, xem {@link #maxBodyBytes}.
 */
@Component
public class PhotoBodyLimitFilter extends OncePerRequestFilter {

  private static final int KB = 1024;
  private static final int MB = 1024 * KB;

  private static final int MOMENT_IMAGE_LIMIT = 10 * MB;
  /** Video gửi dạng base64 trong JSON nên lớn hơn dung lượng thật khoảng 1/3. */
  private static final int VIDEO_LIMIT = 22 * MB;
  /** Ảnh cũng gửi dạng base64: 5 MB ảnh thành khoảng 6,7 MB. */
  private static final int PHOTO_LIMIT = 8 * MB;
  private static final int DEFAULT_LIMIT = 64 * KB;

  private static final Set<String> METHODS_WITHOUT_BODY = Set.of("GET", "HEAD", "DELETE");

  @Override
  protected boolean shouldNotFilter(HttpServletRequest request) {
    String path = request.getRequestURI();
    return !path.startsWith("/posts") && !path.startsWith("/moments");
  }

  @Override
  protected void doFilterInternal(
      HttpServletRequest request, HttpServletResponse response, FilterChain chain)
      throws IOException, ServletException {
    // Nội dung riêng tư: không cho trình duyệt hay proxy lưu lại.
    response.setHeader("Cache-Control", "private, no-store");
    if (METHODS_WITHOUT_BODY.contains(request.getMethod())) {
      chain.doFilter(request, response);
      return;
    }
    // Body nén bị từ chối vì dung lượng sau khi giải nén không kiểm soát được.
    if (request.getHeader("Content-Encoding") != null) {
      response.setStatus(HttpServletResponse.SC_UNSUPPORTED_MEDIA_TYPE);
      return;
    }

    int limit = maxBodyBytes(request.getMethod(), request.getRequestURI());
    if (request.getContentLengthLong() > limit) {
      rejectTooLarge(response);
      return;
    }
    // Content-Length có thể thiếu hoặc sai, nên đọc dư một byte để biết có vượt giới hạn hay không.
    byte[] body = request.getInputStream().readNBytes(limit + 1);
    if (body.length > limit) {
      rejectTooLarge(response);
      return;
    }
    chain.doFilter(new CachedBodyRequest(request, body), response);
  }

  private static int maxBodyBytes(String method, String path) {
    if (method.equals("PUT") && path.matches("/moments/[0-9a-fA-F-]{36}/image")) {
      return MOMENT_IMAGE_LIMIT;
    }
    if (method.equals("POST") && path.equals("/posts/videos")) {
      return VIDEO_LIMIT;
    }
    if (path.equals("/posts/photos") || path.equals("/posts/photos/enhance")) {
      return PHOTO_LIMIT;
    }
    return DEFAULT_LIMIT;
  }

  /** Filter chạy ngoài tầm của GlobalExceptionHandler nên phải tự viết JSON lỗi. */
  private static void rejectTooLarge(HttpServletResponse response) throws IOException {
    response.setStatus(413);
    response.setContentType("application/json");
    response
        .getWriter()
        .write("{\"code\":1102,\"message\":\"Request body too large\",\"result\":null}");
  }
}
