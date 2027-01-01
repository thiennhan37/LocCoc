package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.awt.Color;
import java.awt.Font;
import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.Locale;
import java.util.Set;
import javax.imageio.IIOImage;
import javax.imageio.ImageIO;
import javax.imageio.ImageReader;
import javax.imageio.ImageWriteParam;
import org.springframework.stereotype.Component;

/**
 * Chuyển đổi ảnh giữa các dạng mà hệ thống cần:
 *
 * <ul>
 *   <li>{@link #normalize}: ảnh người dùng tải lên -> PNG chuẩn để lưu trữ
 *   <li>{@link #jpeg}: PNG chuẩn -> JPEG để gửi cho AI
 *   <li>{@link #preview}: PNG chuẩn -> JPEG nhỏ để hiển thị trên bảng tin
 *   <li>{@link #videoPreview}: vẽ ảnh đại diện cho video
 * </ul>
 */
@Component
public class MomentImages {

  private static final int MB = 1024 * 1024;

  private static final Set<String> INPUT_TYPES = Set.of("image/png", "image/jpeg", "image/webp");
  private static final int MAX_INPUT_BYTES = 10 * MB;
  private static final int MAX_JPEG_BYTES = 2 * MB;

  /** Giới hạn số điểm ảnh: một file nhỏ vẫn có thể bung ra rất lớn khi giải nén. */
  private static final int MAX_INPUT_SIDE = 12_000;
  private static final long MAX_INPUT_PIXELS = 40_000_000;

  private static final int STANDARD_SIDE = 1536;
  private static final int PREVIEW_SIDE = 960;
  private static final float PREVIEW_QUALITY = 0.82f;

  private static final int CARD_SIDE = 640;

  /** Kiểm tra ảnh tải lên, thu nhỏ, xoay đúng chiều và bỏ hết metadata (vị trí, thông tin máy). */
  public PhotoDecoder.Photo normalize(byte[] bytes, String mimeType) {
    if (bytes.length > MAX_INPUT_BYTES) {
      throw new AppException(ErrorCode.REQUEST_TOO_LARGE);
    }
    if (!INPUT_TYPES.contains(mimeType)) {
      throw new AppException(ErrorCode.UNSUPPORTED_MEDIA_TYPE);
    }
    try (var input = ImageIO.createImageInputStream(new ByteArrayInputStream(bytes))) {
      var readers = ImageIO.getImageReaders(input);
      if (!readers.hasNext()) {
        throw invalid();
      }
      ImageReader reader = readers.next();
      try {
        reader.setInput(input);
        // Kiểm tra định dạng và kích thước trước khi giải nén toàn bộ ảnh.
        requireDeclaredFormat(reader, mimeType);
        requireReasonableSize(reader);
        BufferedImage scaled =
            fitWithin(
                reader.read(0), STANDARD_SIDE, RenderingHints.VALUE_INTERPOLATION_BICUBIC);
        return toStoredPhoto(ExifOrientation.apply(scaled, ExifOrientation.read(bytes)));
      } finally {
        reader.dispose();
      }
    } catch (IOException | IllegalArgumentException e) {
      throw invalid();
    }
  }

  /** Bản JPEG gửi cho AI đánh chỉ mục. */
  public byte[] jpeg(byte[] png) {
    try {
      BufferedImage image = fitWithin(decode(png), STANDARD_SIDE, null);
      var output = new ByteArrayOutputStream();
      ImageIO.write(image, "jpeg", output);
      return requireJpegWithinLimit(output);
    } catch (IOException e) {
      throw invalid();
    }
  }

  /** Bản nhẹ cho bảng tin; không ảnh hưởng tới ảnh gốc hay bản gửi cho AI. */
  public byte[] preview(byte[] png) {
    try {
      BufferedImage image =
          fitWithin(
              decode(png), PREVIEW_SIDE, RenderingHints.VALUE_INTERPOLATION_BILINEAR);
      return requireJpegWithinLimit(encodeJpeg(image, PREVIEW_QUALITY));
    } catch (IOException e) {
      throw invalid();
    }
  }

  /** Vẽ tấm thẻ có nút phát và thời lượng, thay cho video ở những nơi chỉ hiển thị được ảnh. */
  public byte[] videoPreview(Integer durationMs) {
    var card = new BufferedImage(CARD_SIDE, CARD_SIDE, BufferedImage.TYPE_INT_RGB);
    Graphics2D graphics = card.createGraphics();
    try {
      graphics.setRenderingHint(
          RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
      // Nền tối
      graphics.setColor(new Color(0x1C, 0x1C, 0x1E));
      graphics.fillRect(0, 0, CARD_SIDE, CARD_SIDE);
      // Nút phát: hình tròn vàng và tam giác đen
      graphics.setColor(new Color(0xFF, 0xC9, 0x28));
      graphics.fillOval(250, 250, 140, 140);
      graphics.setColor(new Color(0x14, 0x14, 0x14));
      graphics.fillPolygon(new int[] {302, 302, 356}, new int[] {290, 350, 320}, 3);
      if (durationMs != null && durationMs > 0) {
        // Làm tròn tới giây gần nhất; video tối đa vài giây nên một chữ số là đủ.
        int seconds = Math.max(1, (durationMs + 500) / 1000);
        graphics.setColor(new Color(0xCC, 0xCC, 0xD0));
        graphics.setFont(new Font(Font.SANS_SERIF, Font.BOLD, 26));
        graphics.drawString("0:0" + Math.min(9, seconds), 296, 434);
      }
    } finally {
      graphics.dispose();
    }
    try {
      var output = new ByteArrayOutputStream();
      ImageIO.write(card, "jpeg", output);
      return output.toByteArray();
    } catch (IOException e) {
      throw invalid();
    }
  }

  /** Nội dung thật của file phải đúng với Content-Type mà client khai báo. */
  private static void requireDeclaredFormat(ImageReader reader, String mimeType)
      throws IOException {
    String format = reader.getFormatName().toLowerCase(Locale.ROOT);
    boolean matches =
        mimeType.equals("image/" + format)
            || (mimeType.equals("image/jpeg") && format.equals("jpg"));
    if (!matches) {
      throw invalid();
    }
  }

  private static void requireReasonableSize(ImageReader reader) throws IOException {
    int width = reader.getWidth(0);
    int height = reader.getHeight(0);
    if (width < 1
        || height < 1
        || width > MAX_INPUT_SIDE
        || height > MAX_INPUT_SIDE
        || (long) width * height > MAX_INPUT_PIXELS
        || reader.getNumImages(true) != 1) { // từ chối ảnh động
      throw invalid();
    }
  }

  private static PhotoDecoder.Photo toStoredPhoto(BufferedImage image) throws IOException {
    var output = new ByteArrayOutputStream();
    ImageIO.write(image, "png", output);
    if (output.size() > PhotoStorage.MAX_BYTES) {
      throw new AppException(ErrorCode.REQUEST_TOO_LARGE);
    }
    return new PhotoDecoder.Photo(output.toByteArray(), image.getWidth(), image.getHeight());
  }

  private static BufferedImage decode(byte[] png) throws IOException {
    BufferedImage image = ImageIO.read(new ByteArrayInputStream(png));
    if (image == null) {
      throw invalid();
    }
    return image;
  }

  /**
   * Thu nhỏ để cạnh dài nhất không quá {@code maxSide} (không bao giờ phóng to), đồng thời thay phần
   * trong suốt bằng nền trắng.
   *
   * @param interpolation cách nội suy khi thu nhỏ, null để dùng mặc định của Java
   */
  private static BufferedImage fitWithin(
      BufferedImage source, int maxSide, Object interpolation) {
    double ratio =
        Math.min(1, (double) maxSide / Math.max(source.getWidth(), source.getHeight()));
    int width = Math.max(1, (int) (source.getWidth() * ratio));
    int height = Math.max(1, (int) (source.getHeight() * ratio));
    var result = new BufferedImage(width, height, BufferedImage.TYPE_INT_RGB);
    Graphics2D graphics = result.createGraphics();
    try {
      graphics.setColor(Color.WHITE);
      graphics.fillRect(0, 0, width, height);
      if (interpolation != null) {
        graphics.setRenderingHint(RenderingHints.KEY_INTERPOLATION, interpolation);
      }
      graphics.drawImage(source, 0, 0, width, height, null);
    } finally {
      graphics.dispose();
    }
    return result;
  }

  /** {@code ImageIO.write} không cho chọn chất lượng nên phải dùng trực tiếp writer. */
  private static ByteArrayOutputStream encodeJpeg(BufferedImage image, float quality)
      throws IOException {
    var buffer = new ByteArrayOutputStream();
    var writer = ImageIO.getImageWritersByFormatName("jpeg").next();
    try (var output = ImageIO.createImageOutputStream(buffer)) {
      writer.setOutput(output);
      ImageWriteParam params = writer.getDefaultWriteParam();
      params.setCompressionMode(ImageWriteParam.MODE_EXPLICIT);
      params.setCompressionQuality(quality);
      writer.write(null, new IIOImage(image, null, null), params);
    } finally {
      writer.dispose();
    }
    return buffer;
  }

  private static byte[] requireJpegWithinLimit(ByteArrayOutputStream jpeg) {
    if (jpeg.size() > MAX_JPEG_BYTES) {
      throw invalid();
    }
    return jpeg.toByteArray();
  }

  private static AppException invalid() {
    return new AppException(ErrorCode.INVALID_PARAMETER);
  }
}
