package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.MediaJob;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.repository.MediaJobRepository;
import org.springframework.stereotype.Service;

/**
 * Xếp việc chạy nền vào hàng đợi.
 *
 * <p>Chỉ gọi bên trong transaction đang khóa dòng của bài đó. Nhờ vậy việc và thay đổi của bài được
 * lưu cùng nhau: hoặc có cả hai, hoặc không có gì.
 */
@Service
public class MediaJobs {

  private final MediaJobRepository jobs;

  public MediaJobs(MediaJobRepository jobs) {
    this.jobs = jobs;
  }

  /** Thêm việc mới, hoặc cho chạy lại nếu bài đã từng có việc cùng loại. */
  public void enqueue(Post post, String operation) {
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
    enqueue(post, MediaJob.OBJECT_CLEANUP);
    enqueue(post, MediaJob.DELETE_INDEX);
  }
}
