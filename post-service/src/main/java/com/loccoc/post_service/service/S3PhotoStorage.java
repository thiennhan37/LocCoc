package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import software.amazon.awssdk.core.exception.SdkException;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.DeleteObjectRequest;
import software.amazon.awssdk.services.s3.model.GetObjectRequest;
import software.amazon.awssdk.services.s3.model.HeadObjectRequest;
import software.amazon.awssdk.services.s3.model.NoSuchKeyException;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;
import software.amazon.awssdk.services.s3.model.S3Exception;

/** Lưu ảnh và video trên S3 (hoặc kho tương thích S3 như SeaweedFS). */
public class S3PhotoStorage implements PhotoStorage {

  private static final Set<String> VIDEO_TYPES = Set.of("video/mp4", "video/quicktime");

  /** Những điểm khác nhau giữa ảnh và video; phần xử lý còn lại dùng chung. */
  private enum Kind {
    PHOTO(".png", MAX_BYTES, "photo-sha256"),
    VIDEO(".mp4", MAX_VIDEO_BYTES, "video-sha256");

    final String extension;
    final int maxBytes;
    final String hashMetadata;

    Kind(String extension, int maxBytes, String hashMetadata) {
      this.extension = extension;
      this.maxBytes = maxBytes;
      this.hashMetadata = hashMetadata;
    }

    String key(UUID id) {
      return "posts/" + id + extension;
    }
  }

  private record StoredObject(byte[] bytes, String contentType) {}

  private final S3Client client;
  private final String bucket;
  private final LegacyPhotoReader legacy;

  public S3PhotoStorage(S3Client client, String bucket, LegacyPhotoReader legacy) {
    if (bucket == null || bucket.isBlank()) {
      throw new IllegalArgumentException("Post S3 bucket is required");
    }
    this.client = client;
    this.bucket = bucket;
    this.legacy = legacy;
  }

  // ----- Ảnh -----

  @Override
  public boolean save(UUID id, byte[] bytes, UUID ownerId, String caption) {
    return put(Kind.PHOTO, id, bytes, "image/png", ownerId, caption);
  }

  /** Không có trên S3 thì tìm tiếp ở thư mục ảnh cũ. */
  @Override
  public byte[] read(UUID id) {
    try {
      return get(Kind.PHOTO, id).bytes();
    } catch (SdkException | IOException e) {
      if (isMissing(e)) {
        return legacy.read(id);
      }
      throw unavailable();
    }
  }

  @Override
  public void discard(UUID id) {
    delete(Kind.PHOTO, id);
  }

  // ----- Video -----

  @Override
  public boolean saveVideo(
      UUID id, byte[] bytes, String contentType, UUID ownerId, String caption) {
    requireWithinLimit(Kind.VIDEO, bytes);
    if (!VIDEO_TYPES.contains(contentType)) {
      throw new AppException(ErrorCode.UNSUPPORTED_MEDIA_TYPE);
    }
    return put(Kind.VIDEO, id, bytes, contentType, ownerId, caption);
  }

  @Override
  public StoredVideo readVideo(UUID id) {
    try {
      StoredObject video = get(Kind.VIDEO, id);
      // Kiểu ghi trên S3 không dùng được thì nhận diện lại từ nội dung file.
      boolean knownType =
          video.contentType() != null && VIDEO_TYPES.contains(video.contentType());
      return new StoredVideo(
          video.bytes(),
          knownType ? video.contentType() : VideoDecoder.detectContentType(video.bytes()));
    } catch (SdkException | IOException e) {
      if (isMissing(e)) {
        throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
      }
      throw unavailable();
    }
  }

  @Override
  public void discardVideo(UUID id) {
    delete(Kind.VIDEO, id);
  }

  // ----- Thao tác S3 dùng chung -----

  /** {@code ifNoneMatch("*")}: S3 chỉ ghi khi file chưa tồn tại, nên không bao giờ ghi đè. */
  private boolean put(
      Kind kind, UUID id, byte[] bytes, String contentType, UUID ownerId, String caption) {
    requireWithinLimit(kind, bytes);
    Map<String, String> metadata = metadata(kind, bytes, ownerId, caption);
    var request =
        PutObjectRequest.builder()
            .bucket(bucket)
            .key(kind.key(id))
            .contentType(contentType)
            .metadata(metadata)
            .cacheControl("private, no-store")
            .ifNoneMatch("*")
            .build();
    try {
      client.putObject(request, RequestBody.fromBytes(bytes));
      return true;
    } catch (S3Exception e) {
      switch (e.statusCode()) {
        case 412 -> { // file đã tồn tại
          requireIdentical(kind, id, bytes, metadata);
          return false;
        }
        case 409 -> throw new AppException(ErrorCode.CONFLICT); // có lượt ghi khác cùng lúc
        default -> throw unavailable();
      }
    } catch (SdkException e) {
      throw unavailable();
    }
  }

  /**
   * File đã tồn tại thường là do lần ghi trước thành công nhưng mất phản hồi giữa đường. Nếu giống
   * hệt thì coi như đã lưu xong, khác thì báo xung đột.
   */
  private void requireIdentical(
      Kind kind, UUID id, byte[] bytes, Map<String, String> expectedMetadata) {
    try {
      var stored =
          client.headObject(
              HeadObjectRequest.builder().bucket(bucket).key(kind.key(id)).build());
      boolean identical =
          stored != null
              && stored.metadata().entrySet().containsAll(expectedMetadata.entrySet())
              && Arrays.equals(get(kind, id).bytes(), bytes);
      if (!identical) {
        throw new AppException(ErrorCode.CONFLICT);
      }
    } catch (SdkException | IOException e) {
      throw unavailable();
    }
  }

  private StoredObject get(Kind kind, UUID id) throws IOException {
    var request = GetObjectRequest.builder().bucket(bucket).key(kind.key(id)).build();
    try (var input = client.getObject(request)) {
      byte[] bytes = input.readNBytes(kind.maxBytes + 1);
      if (bytes.length > kind.maxBytes) {
        // abort() ngắt ngay; nếu chỉ close() thì SDK có thể tải nốt phần còn lại.
        input.abort();
        throw unavailable();
      }
      var response = input.response();
      return new StoredObject(bytes, response == null ? null : response.contentType());
    }
  }

  private void delete(Kind kind, UUID id) {
    try {
      client.deleteObject(
          DeleteObjectRequest.builder().bucket(bucket).key(kind.key(id)).build());
    } catch (SdkException e) {
      throw unavailable();
    }
  }

  /** Thông tin lưu kèm file để sau này nhận ra một lần gửi lại. Chú thích chỉ lưu dạng băm. */
  private static Map<String, String> metadata(
      Kind kind, byte[] bytes, UUID ownerId, String caption) {
    // Tiền tố "text:" để phân biệt không có chú thích với chú thích có nội dung là "null".
    String captionSource = caption == null ? "null" : "text:" + caption;
    return Map.of(
        "owner-id", ownerId.toString(),
        kind.hashMetadata, Hashes.sha256(bytes),
        "caption-sha256", Hashes.sha256(captionSource.getBytes(StandardCharsets.UTF_8)));
  }

  /** Chỉ đúng khi thiếu file; thiếu cả bucket (cũng là 404) là lỗi cấu hình nên không tính. */
  private static boolean isMissing(Exception e) {
    if (e instanceof NoSuchKeyException) {
      return true;
    }
    return e instanceof S3Exception s3
        && s3.statusCode() == 404
        && s3.awsErrorDetails() != null
        && "NoSuchKey".equals(s3.awsErrorDetails().errorCode());
  }

  private static void requireWithinLimit(Kind kind, byte[] bytes) {
    if (bytes.length > kind.maxBytes) {
      throw new AppException(ErrorCode.REQUEST_TOO_LARGE);
    }
  }

  private static AppException unavailable() {
    return new AppException(ErrorCode.SERVICE_UNAVAILABLE);
  }
}
