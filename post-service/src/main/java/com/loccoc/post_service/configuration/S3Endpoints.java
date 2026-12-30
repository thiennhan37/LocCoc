package com.loccoc.post_service.configuration;

import java.net.URI;
import java.util.Set;

/** Kiểm tra địa chỉ S3 đọc từ cấu hình. */
final class S3Endpoints {

  private S3Endpoints() {}

  /** Chỉ nhận địa chỉ http(s) có host, không kèm user, query hay fragment. */
  static URI parse(String url, String errorMessage) {
    URI uri = URI.create(url);
    if (!Set.of("http", "https").contains(uri.getScheme())
        || uri.getHost() == null
        || uri.getUserInfo() != null
        || uri.getQuery() != null
        || uri.getFragment() != null) {
      throw new IllegalArgumentException(errorMessage);
    }
    return uri;
  }
}
