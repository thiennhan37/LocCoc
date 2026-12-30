package com.loccoc.api_gateway.service;

import java.net.URI;
import java.util.regex.Pattern;

/** Các quy tắc nhận diện đường dẫn, gom một chỗ để các service của gateway dùng thống nhất. */
public final class GatewayPaths {

  private static final Pattern PROFILE_MEDIA = Pattern.compile("/users/me/media/(avatar|cover)");
  private static final Pattern MOMENT_IMAGE = Pattern.compile("/moments/[0-9a-f-]{36}/image");
  private static final Pattern POST_MEDIA = Pattern.compile("/posts/media/[0-9a-fA-F-]{36}");
  private static final Pattern CHAT_GIF = Pattern.compile("/chat/gifs/[a-z0-9_-]{1,40}\\.gif");

  private GatewayPaths() {}

  /**
   * Đường dẫn "mập mờ" là đường dẫn mà gateway và service đích có thể hiểu khác nhau: ký tự mã hóa
   * (%2e), dấu \, hai dấu // hoặc "..". Kẻ tấn công có thể lợi dụng để vượt qua bước kiểm tra
   * quyền, nên ta chặn từ đầu.
   */
  public static boolean isAmbiguous(String rawPath) {
    if (rawPath == null || rawPath.isEmpty()) {
      return true;
    }
    String path = stripTrailingSlash(rawPath);
    if (path.indexOf('%') >= 0 || path.indexOf('\\') >= 0 || path.contains("//")) {
      return true;
    }
    for (String segment : path.split("/")) {
      if (segment.equals(".") || segment.equals("..")) {
        return true;
      }
    }
    return false;
  }

  /** Bỏ một dấu / ở cuối, riêng đường dẫn gốc "/" thì giữ nguyên. */
  static String stripTrailingSlash(String path) {
    return path.length() > 1 && path.endsWith("/") ? path.substring(0, path.length() - 1) : path;
  }

  /** Đúng bằng {@code root} hoặc nằm bên dưới nó; "/aibot" không được tính là thuộc "/ai". */
  static boolean isUnder(String path, String root) {
    return path.equals(root) || path.startsWith(root + "/");
  }

  /** Upload ảnh đại diện, ảnh bìa hoặc ảnh moment (gửi thẳng dữ liệu nhị phân bằng PUT). */
  static boolean isImageUpload(String method, String path) {
    return method.equals("PUT")
        && (PROFILE_MEDIA.matcher(path).matches() || MOMENT_IMAGE.matcher(path).matches());
  }

  static boolean isMomentImageDownload(String method, String path) {
    return method.equals("GET") && MOMENT_IMAGE.matcher(path).matches();
  }

  static boolean isPostMediaDownload(String method, String path) {
    return method.equals("GET") && POST_MEDIA.matcher(path).matches();
  }

  static boolean isVideoPost(String method, String path) {
    return method.equals("POST") && path.equals("/posts/videos");
  }

  static boolean isAiPreview(String method, String path) {
    return method.equals("POST") && path.equals("/posts/photos/enhance");
  }

  static boolean isMomentSearch(String method, String path) {
    return method.equals("POST") && path.equals("/moments/search");
  }

  static boolean isChatGif(String method, String path) {
    return method.equals("GET") && CHAT_GIF.matcher(path).matches();
  }

  /** Nối đường dẫn vào sau địa chỉ gốc của service mà không bị thừa dấu /. */
  static URI append(URI origin, String pathAndQuery) {
    return URI.create(origin.toString().replaceAll("/$", "") + pathAndQuery);
  }
}
