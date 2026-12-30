package com.loccoc.post_service.service;

import java.awt.image.BufferedImage;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;

/**
 * Xử lý hướng ảnh ghi trong EXIF.
 *
 * <p>Điện thoại thường lưu ảnh theo chiều của cảm biến rồi ghi thêm một số từ 1 đến 8 cho biết phải
 * xoay/lật thế nào khi hiển thị. Vì ta xóa hết EXIF (có chứa vị trí, thông tin máy), nên phải xoay
 * ảnh thật trước khi lưu, nếu không ảnh sẽ bị nằm ngang.
 */
final class ExifOrientation {

  /** Giá trị "không cần xoay", cũng là giá trị trả về khi không đọc được. */
  static final int NORMAL = 1;

  // Các dấu hiệu (marker) trong file JPEG, byte đứng sau 0xFF.
  private static final int JPEG_START_OF_SCAN = 0xDA;
  private static final int JPEG_END_OF_IMAGE = 0xD9;
  private static final int JPEG_APP1 = 0xE1;

  private static final int ORIENTATION_TAG = 274;
  private static final int TYPE_SHORT = 3;
  private static final int TIFF_ENTRY_BYTES = 12;
  private static final int MAX_TIFF_ENTRIES = 256;

  private ExifOrientation() {}

  /** Tìm hướng ảnh trong file JPEG hoặc WebP. File hỏng hoặc không có EXIF thì trả về NORMAL. */
  static int read(byte[] bytes) {
    try {
      if (isJpeg(bytes)) {
        return readJpeg(bytes);
      }
      if (isWebp(bytes)) {
        return readWebp(bytes);
      }
    } catch (RuntimeException ignored) {
      // EXIF hỏng không đáng để từ chối cả bức ảnh.
    }
    return NORMAL;
  }

  /** Trả về ảnh mới đã xoay/lật đúng chiều. */
  static BufferedImage apply(BufferedImage source, int orientation) {
    if (orientation <= NORMAL || orientation > 8) {
      return source;
    }
    int width = source.getWidth();
    int height = source.getHeight();
    int maxX = width - 1;
    int maxY = height - 1;
    // Từ 5 trở lên là các trường hợp xoay 90 độ, nên chiều rộng và chiều cao đổi chỗ.
    boolean swapsSides = orientation >= 5;
    var result =
        new BufferedImage(
            swapsSides ? height : width,
            swapsSides ? width : height,
            BufferedImage.TYPE_INT_RGB);
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        int color = source.getRGB(x, y);
        switch (orientation) {
          case 2 -> result.setRGB(maxX - x, y, color); // lật ngang
          case 3 -> result.setRGB(maxX - x, maxY - y, color); // xoay 180 độ
          case 4 -> result.setRGB(x, maxY - y, color); // lật dọc
          case 5 -> result.setRGB(y, x, color); // lật qua đường chéo chính
          case 6 -> result.setRGB(maxY - y, x, color); // xoay 90 độ theo chiều kim đồng hồ
          case 7 -> result.setRGB(maxY - y, maxX - x, color); // lật qua đường chéo phụ
          case 8 -> result.setRGB(y, maxX - x, color); // xoay 90 độ ngược chiều kim đồng hồ
          default -> throw new IllegalStateException("Unreachable orientation");
        }
      }
    }
    return result;
  }

  private static boolean isJpeg(byte[] bytes) {
    return bytes.length > 4 && unsigned(bytes[0]) == 0xFF && unsigned(bytes[1]) == 0xD8;
  }

  private static boolean isWebp(byte[] bytes) {
    return bytes.length > 12 && bytes[0] == 'R' && bytes[8] == 'W';
  }

  /** JPEG là chuỗi các đoạn: FF, loại đoạn, độ dài 2 byte (tính cả chính nó), rồi tới dữ liệu. */
  private static int readJpeg(byte[] bytes) {
    int at = 2;
    while (at + 4 <= bytes.length && unsigned(bytes[at]) == 0xFF) {
      int marker = unsigned(bytes[at + 1]);
      if (marker == JPEG_START_OF_SCAN || marker == JPEG_END_OF_IMAGE) {
        break;
      }
      int length = (unsigned(bytes[at + 2]) << 8) | unsigned(bytes[at + 3]);
      int end = at + 2 + length;
      if (length < 2 || end > bytes.length) {
        break;
      }
      if (marker == JPEG_APP1 && length >= 8 && hasText(bytes, at + 4, "Exif")) {
        // Bỏ qua 4 byte đầu đoạn và 6 byte "Exif\0\0".
        return readTiff(bytes, at + 10, end);
      }
      at = end;
    }
    return NORMAL;
  }

  /** WebP là chuỗi các khối: tên 4 ký tự, độ dài 4 byte, dữ liệu, đệm cho chẵn byte. */
  private static int readWebp(byte[] bytes) {
    var buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN);
    int at = 12;
    while (at + 8 <= bytes.length) {
      int length = buffer.getInt(at + 4);
      if (length < 0 || length > bytes.length - at - 8) {
        break;
      }
      int start = at + 8;
      int end = start + length;
      if (hasText(bytes, at, "EXIF")) {
        // Một số phần mềm vẫn ghi thêm "Exif\0\0" ở đầu như trong JPEG.
        boolean hasPrefix = length > 6 && hasText(bytes, start, "Ex");
        return readTiff(bytes, hasPrefix ? start + 6 : start, end);
      }
      at = end + (length & 1);
    }
    return NORMAL;
  }

  /** Phần EXIF dùng cấu trúc TIFF: phần đầu 8 byte, rồi tới bảng các thẻ, mỗi thẻ 12 byte. */
  private static int readTiff(byte[] bytes, int start, int end) {
    if (start < 0 || end > bytes.length || end - start < 8) {
      return NORMAL;
    }
    boolean littleEndian = hasText(bytes, start, "II");
    if (!littleEndian && !hasText(bytes, start, "MM")) {
      return NORMAL;
    }
    var buffer =
        ByteBuffer.wrap(bytes)
            .order(littleEndian ? ByteOrder.LITTLE_ENDIAN : ByteOrder.BIG_ENDIAN);
    if (buffer.getShort(start + 2) != 42) { // số nhận dạng cố định của TIFF
      return NORMAL;
    }
    long tableOffset = Integer.toUnsignedLong(buffer.getInt(start + 4));
    if (tableOffset < 8 || tableOffset > end - start - 2) {
      return NORMAL;
    }
    int table = start + (int) tableOffset;
    int count = Math.min(Short.toUnsignedInt(buffer.getShort(table)), MAX_TIFF_ENTRIES);
    for (int i = 0; i < count; i++) {
      int entry = table + 2 + i * TIFF_ENTRY_BYTES;
      if (entry + TIFF_ENTRY_BYTES > end) {
        break;
      }
      boolean isOrientation =
          Short.toUnsignedInt(buffer.getShort(entry)) == ORIENTATION_TAG
              && buffer.getShort(entry + 2) == TYPE_SHORT
              && buffer.getInt(entry + 4) == 1;
      if (isOrientation) {
        int value = Short.toUnsignedInt(buffer.getShort(entry + 8));
        return value >= 1 && value <= 8 ? value : NORMAL;
      }
    }
    return NORMAL;
  }

  private static boolean hasText(byte[] bytes, int at, String text) {
    for (int i = 0; i < text.length(); i++) {
      if (bytes[at + i] != text.charAt(i)) {
        return false;
      }
    }
    return true;
  }

  private static int unsigned(byte value) {
    return value & 0xFF;
  }
}
