package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.Base64;
import javax.imageio.ImageIO;
import javax.imageio.ImageReader;
import org.springframework.stereotype.Component;

/** Kiểm tra ảnh PNG mà ứng dụng di động gửi lên dưới dạng base64. */
@Component
public class PhotoDecoder {

  /** Ảnh PNG đã được kiểm tra. */
  public record Photo(byte[] bytes, int width, int height) {}

  private static final int MAX_SIDE = 2048;

  public Photo decode(String base64) {
    try {
      byte[] bytes = Base64.getDecoder().decode(base64);
      requireWithinLimit(bytes);
      try (var input = ImageIO.createImageInputStream(new ByteArrayInputStream(bytes))) {
        var readers = ImageIO.getImageReaders(input);
        if (!readers.hasNext()) {
          throw invalid();
        }
        ImageReader reader = readers.next();
        try {
          reader.setInput(input);
          return sanitize(reader);
        } finally {
          reader.dispose();
        }
      }
    } catch (IOException | IllegalArgumentException e) {
      throw invalid();
    }
  }

  /**
   * Giải nén rồi nén lại thành PNG mới. Nhờ vậy metadata và mọi dữ liệu lạ giấu trong file gốc đều bị
   * loại bỏ, chỉ còn lại điểm ảnh.
   */
  private static Photo sanitize(ImageReader reader) throws IOException {
    int width = reader.getWidth(0);
    int height = reader.getHeight(0);
    if (!reader.getFormatName().equalsIgnoreCase("png")
        || width < 1
        || height < 1
        || width > MAX_SIDE
        || height > MAX_SIDE) {
      throw invalid();
    }
    var output = new ByteArrayOutputStream();
    ImageIO.write(reader.read(0), "png", output);
    byte[] sanitized = output.toByteArray();
    requireWithinLimit(sanitized);
    return new Photo(sanitized, width, height);
  }

  private static void requireWithinLimit(byte[] bytes) {
    if (bytes.length > PhotoStorage.MAX_BYTES) {
      throw new AppException(ErrorCode.REQUEST_TOO_LARGE);
    }
  }

  private static AppException invalid() {
    return new AppException(ErrorCode.INVALID_PARAMETER);
  }
}
