package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.NoSuchFileException;
import java.nio.file.Path;
import java.util.UUID;

/**
 * Đọc ảnh PNG còn nằm trên ổ đĩa từ thời chưa dùng S3. Chỉ dùng trong giai đoạn chuyển tiếp, không
 * bao giờ ghi hay xóa file cũ.
 */
public class LegacyPhotoReader {

  private final Path root;
  private final boolean enabled;

  public LegacyPhotoReader(String directory, boolean enabled) {
    this.enabled = enabled;
    this.root = directory.isBlank() ? null : Path.of(directory).toAbsolutePath().normalize();
    if (enabled && root == null) {
      throw new IllegalArgumentException("Legacy directory is required when fallback is enabled");
    }
  }

  public byte[] read(UUID id) {
    if (!enabled) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }
    Path file = root.resolve(id + ".png");
    // NOFOLLOW_LINKS: không đi theo symlink, để không ai trỏ file ảnh sang một file nhạy cảm.
    if (!Files.isRegularFile(file, LinkOption.NOFOLLOW_LINKS)) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }
    try (var input = Files.newInputStream(file, LinkOption.NOFOLLOW_LINKS)) {
      byte[] bytes = input.readNBytes(PhotoStorage.MAX_BYTES + 1);
      if (bytes.length > PhotoStorage.MAX_BYTES) {
        throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
      }
      return bytes;
    } catch (NoSuchFileException e) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    } catch (IOException e) {
      throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    }
  }
}
