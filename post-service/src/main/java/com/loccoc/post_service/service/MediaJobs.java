package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.MediaJob;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.repository.ImageDescriptionRepository;
import com.loccoc.post_service.repository.MediaJobRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

/**
 * Xếp việc chạy nền vào hàng đợi.
 *
 * <p>Chỉ gọi bên trong transaction đang khóa dòng của bài đó. Nhờ vậy việc và thay đổi của bài được
 * lưu cùng nhau: hoặc có cả hai, hoặc không có gì.
 */
@Service
public class MediaJobs {

  /** Tên việc mô tả ảnh, xem {@link MediaJob#DESCRIBE}. */
  public static final String DESCRIPTION = MediaJob.DESCRIBE;

  /** Phiên bản của bộ mô tả ảnh đang dùng. */
  static final String DESCRIPTION_VERSION = "v1";

  private final MediaJobRepository jobs;
  private final ImageDescriptionRepository descriptions;
  private final boolean describeImages;

  public MediaJobs(
      MediaJobRepository jobs,
      ImageDescriptionRepository descriptions,
      @Value("${post.image-description-enabled:false}") boolean describeImages) {
    this.jobs = jobs;
    this.descriptions = descriptions;
    this.describeImages = describeImages;
  }

  /** Thêm việc mới, hoặc cho chạy lại nếu bài đã từng có việc cùng loại. */
  public void enqueue(Post post, String operation) {
    if (describeImages && operation.equals(MediaJob.INDEX)) {
      enqueueDescriptionOnce(post);
    }
    MediaJob job =
        jobs.findByPostIdAndOperation(post.getId(), operation)
            .orElseGet(() -> new MediaJob(post.getId(), operation));
    // Đang được đánh chỉ mục thì để yên, tránh hai worker cùng làm một ảnh.
    if (operation.equals(MediaJob.INDEX) && job.isLeased()) {
      return;
    }
    job.reset();
    jobs.save(job);
  }

  /** Dọn sạch dữ liệu của một bài đã xóa: file trên S3 và chỉ mục bên ai-service. */
  public void erase(Post post) {
    descriptions.deleteByAssetId(post.asset());
    enqueue(post, MediaJob.OBJECT_CLEANUP);
    enqueue(post, MediaJob.DELETE_INDEX);
  }

  /** Mỗi ảnh chỉ cần mô tả một lần, vì mỗi lần gọi AI đều tốn phí. */
  private void enqueueDescriptionOnce(Post post) {
    boolean described =
        descriptions.existsByAssetIdAndConfigVersion(post.asset(), DESCRIPTION_VERSION);
    if (!described && jobs.findByPostIdAndOperation(post.getId(), MediaJob.DESCRIBE).isEmpty()) {
      jobs.save(new MediaJob(post.getId(), MediaJob.DESCRIBE));
    }
  }
}
