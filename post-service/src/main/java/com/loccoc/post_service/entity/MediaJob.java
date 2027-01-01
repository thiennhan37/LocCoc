package com.loccoc.post_service.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import java.time.Instant;
import java.util.UUID;
import lombok.Getter;

/**
 * Một việc chạy nền cần làm cho bài đăng, do {@code MediaWorker} xử lý.
 *
 * <p>Việc được lưu trong database nên không bị mất khi service khởi động lại. Mỗi bài chỉ có tối đa
 * một việc cho mỗi loại.
 *
 * <p>Cơ chế "thuê" (lease): worker nhận việc sẽ giữ một mã thuê có thời hạn. Nếu worker chết giữa
 * chừng, hết hạn thuê thì worker khác được nhận lại.
 */
@Entity
@Table(
    name = "post_media_jobs",
    uniqueConstraints = @UniqueConstraint(columnNames = {"post_id", "operation"}))
@Getter
public class MediaJob {

  /** Đánh chỉ mục ảnh để tìm kiếm bằng AI. */
  public static final String INDEX = "index";
  /** Xóa file ảnh/video trên S3. */
  public static final String OBJECT_CLEANUP = "object_cleanup";
  /** Xóa chỉ mục của ảnh bên ai-service. */
  public static final String DELETE_INDEX = "delete";

  /** Nhờ AI mô tả các vật thể trong ảnh; số phiên bản đổi khi cách mô tả thay đổi. */
  public static final String DESCRIBE = "describe_image_v1";

  private static final int LEASE_SECONDS = 120;
  private static final int DEFER_SECONDS = 60;
  private static final int MAX_RETRY_DELAY_SECONDS = 3600;

  @Id private UUID id;

  @Column(name = "post_id", nullable = false)
  private UUID postId;

  @Column(nullable = false)
  private String operation;

  /** Số lần đã thất bại. */
  @Column(nullable = false)
  private int attempts;

  /** Chưa được chạy trước thời điểm này. */
  @Column(name = "available_at", nullable = false)
  private Instant availableAt;

  @Column(nullable = false)
  private boolean done;

  /** Mã của lượt thuê hiện tại, null nếu chưa ai nhận. */
  private UUID lease;

  @Column(name = "lease_until")
  private Instant leaseUntil;

  protected MediaJob() {}

  public MediaJob(UUID postId, String operation) {
    this.id = UUID.randomUUID();
    this.postId = postId;
    this.operation = operation;
    this.availableAt = Instant.now();
  }

  public boolean available() {
    Instant now = Instant.now();
    return !done && !availableAt.isAfter(now) && (leaseUntil == null || leaseUntil.isBefore(now));
  }

  /** Có worker khác đang giữ việc này và chưa hết hạn thuê. */
  public boolean isLeased() {
    return leaseUntil != null && leaseUntil.isAfter(Instant.now());
  }

  /** Nhận việc; trả về mã thuê để sau này chứng minh mình vẫn đang giữ việc. */
  public UUID claim() {
    lease = UUID.randomUUID();
    leaseUntil = Instant.now().plusSeconds(LEASE_SECONDS);
    return lease;
  }

  public void complete() {
    done = true;
    release();
  }

  /** Hoãn lại mà không tính là thất bại, ví dụ khi AI đang tắt. */
  public void defer() {
    release();
    availableAt = Instant.now().plusSeconds(DEFER_SECONDS);
  }

  /** Thất bại: thử lại sau 10, 20, 40... giây, tăng gấp đôi mỗi lần và không quá 1 giờ. */
  public void retry() {
    release();
    attempts = Math.min(30, attempts + 1);
    long delaySeconds = Math.min(MAX_RETRY_DELAY_SECONDS, 5L << Math.min(attempts, 10));
    availableAt = Instant.now().plusSeconds(delaySeconds);
  }

  /** Đưa về trạng thái như mới để chạy lại từ đầu. */
  public void reset() {
    release();
    done = false;
    attempts = 0;
    availableAt = Instant.now();
  }

  private void release() {
    lease = null;
    leaseUntil = null;
  }
}
