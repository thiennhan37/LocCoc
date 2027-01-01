package com.loccoc.api_gateway.service;

import com.loccoc.api_gateway.configuration.GatewayProperties;

/**
 * Giới hạn kích thước và thời gian áp dụng cho một request được chuyển tiếp.
 *
 * <p>Ảnh, video và AI cần giới hạn rộng hơn mức mặc định, nên được khai báo riêng tại đây.
 */
record ProxyLimits(int maxRequestBytes, int maxResponseBytes, long timeoutMs) {

  static final int MB = 1024 * 1024;

  private static final long MEDIA_TIMEOUT_MS = 60_000L;
  private static final long AI_PREVIEW_TIMEOUT_MS = 75_000L;

  static ProxyLimits of(String method, String path, GatewayProperties properties) {
    int defaultBytes = properties.maxBodyBytes();

    if (GatewayPaths.isAiPreview(method, path)) {
      return new ProxyLimits(defaultBytes, 28 * MB, AI_PREVIEW_TIMEOUT_MS);
    }
    if (GatewayPaths.isImageUpload(method, path)) {
      int uploadBytes = path.endsWith("/avatar") ? 5 * MB : 10 * MB;
      return new ProxyLimits(uploadBytes, defaultBytes, MEDIA_TIMEOUT_MS);
    }
    if (GatewayPaths.isVideoPost(method, path)) {
      // Video tối đa 15 MB nhưng gửi dạng base64 trong JSON nên dung lượng tăng khoảng 1/3.
      return new ProxyLimits(22 * MB, defaultBytes, MEDIA_TIMEOUT_MS);
    }
    if (GatewayPaths.isPostMediaDownload(method, path)) {
      return new ProxyLimits(defaultBytes, 16 * MB, MEDIA_TIMEOUT_MS);
    }
    if (GatewayPaths.isMomentImageDownload(method, path)) {
      return new ProxyLimits(defaultBytes, 5 * MB, properties.requestTimeoutMs());
    }
    return new ProxyLimits(defaultBytes, defaultBytes, properties.requestTimeoutMs());
  }
}
