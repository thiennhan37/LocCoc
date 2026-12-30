package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.MediaJob;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.repository.MediaJobRepository;
import com.loccoc.post_service.repository.PostRepository;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Objects;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.env.Environment;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Xử lý các {@link MediaJob} trong nền: đánh chỉ mục ảnh cho AI, xóa file và xóa chỉ mục.
 *
 * <p>Mỗi việc đi qua ba bước:
 *
 * <ol>
 *   <li>{@link #claim}: mở transaction ngắn để nhận việc.
 *   <li>{@link #execute}: gọi S3/ai-service, <b>không</b> giữ transaction vì có thể rất lâu.
 *   <li>{@link #settle}: mở transaction ngắn để ghi kết quả, nếu vẫn còn giữ quyền thuê.
 * </ol>
 */
@Component
public class MediaWorker {

  private static final Logger LOG = LoggerFactory.getLogger(MediaWorker.class);

  private static final int MAX_JOBS_PER_TICK = 10;
  private static final int MAX_INDEX_ATTEMPTS = 8;
  private static final Duration DRAFT_LIFETIME = Duration.ofDays(1);

  /** Việc đã nhận, kèm mã thuê để đối chiếu khi ghi kết quả. */
  private record Work(UUID jobId, UUID lease, Post post, String operation) {

    boolean isIndex() {
      return operation.equals(MediaJob.INDEX);
    }
  }

  private final PostRepository posts;
  private final MediaJobRepository jobs;
  private final MediaJobs queue;
  private final PhotoStorage storage;
  private final MomentImages images;
  private final MomentAiClient ai;
  private final Environment env;
  private final TransactionTemplate tx;

  public MediaWorker(
      PostRepository posts,
      MediaJobRepository jobs,
      MediaJobs queue,
      PhotoStorage storage,
      MomentImages images,
      MomentAiClient ai,
      Environment env,
      PlatformTransactionManager manager) {
    this.posts = posts;
    this.jobs = jobs;
    this.queue = queue;
    this.storage = storage;
    this.images = images;
    this.ai = ai;
    this.env = env;
    this.tx = new TransactionTemplate(manager);
  }

  @Scheduled(fixedDelayString = "${post.worker-delay-ms:2000}")
  public void tick() {
    if (!env.getProperty("post.worker-enabled", Boolean.class, true)) {
      return;
    }
    expireDrafts();
    int processed = 0;
    while (processed < MAX_JOBS_PER_TICK && runOne()) {
      processed++;
    }
  }

  /**
   * Xử lý một việc.
   *
   * @return false nếu hàng đợi đang trống
   */
  public boolean runOne() {
    List<UUID> candidates = jobs.candidates();
    if (candidates.isEmpty()) {
      return false;
    }
    Work work = claim(candidates.getFirst());
    if (work != null) {
      boolean success = execute(work);
      settle(work, success);
    }
    return true;
  }

  /** Dọn các bản nháp quá một ngày mà không có file nào được tải lên. */
  public void expireDrafts() {
    for (UUID id : posts.expiredDrafts(draftCutoff())) {
      tx.executeWithoutResult(
          status -> {
            // Kiểm tra lại sau khi khóa, vì bài có thể vừa được kích hoạt.
            Post post = posts.lockById(id).orElse(null);
            if (post != null
                && !post.isDeleted()
                && post.isDraft()
                && post.getCreatedAt().isBefore(draftCutoff())) {
              post.tombstone();
              queue.erase(post);
            }
          });
    }
  }

  private static Instant draftCutoff() {
    return Instant.now().minus(DRAFT_LIFETIME);
  }

  /** Trả về null nếu việc không còn cần làm, hoặc chưa làm được lúc này. */
  private Work claim(UUID jobId) {
    MediaJob candidate = jobs.findById(jobId).orElse(null);
    if (candidate == null) {
      return null;
    }
    return tx.execute(
        status -> {
          // Luôn khóa bài trước rồi mới khóa việc, giống mọi nơi khác, để tránh deadlock.
          Post post = posts.lockById(candidate.getPostId()).orElse(null);
          MediaJob job = jobs.lockById(jobId).orElse(null);
          if (job == null || !job.available()) {
            return null;
          }
          if (post == null) {
            job.complete();
            return null;
          }
          boolean isIndex = job.getOperation().equals(MediaJob.INDEX);
          if (isIndex && (post.isDeleted() || !post.isActive())) {
            // Một worker đã chết có thể kịp gửi ảnh sang AI trước khi bài bị xóa, nên phải xóa lại.
            if (post.isDeleted()) {
              queue.enqueue(post, MediaJob.DELETE_INDEX);
            }
            job.complete();
            return null;
          }
          if (!isIndex && !post.isDeleted()) {
            // Tuyệt đối không dọn dữ liệu của một bài vẫn còn tồn tại.
            job.complete();
            return null;
          }
          boolean needsAi =
              !job.getOperation().equals(MediaJob.OBJECT_CLEANUP) && post.isPhoto();
          if (needsAi && !ai.enabled()) {
            job.defer();
            return null;
          }
          return new Work(jobId, job.claim(), post, job.getOperation());
        });
  }

  /** Trả về true nếu thành công. Lỗi được ghi log rồi để {@link #settle} hẹn giờ thử lại. */
  private boolean execute(Work work) {
    Post post = work.post();
    try {
      switch (work.operation()) {
        // Video không được đánh chỉ mục nên hai việc liên quan tới AI chỉ áp dụng cho ảnh.
        case MediaJob.INDEX -> {
          if (post.isPhoto()) {
            ai.index(post, images.jpeg(storage.read(post.getId())));
          }
        }
        case MediaJob.DELETE_INDEX -> {
          if (post.isPhoto()) {
            ai.delete(post);
          }
        }
        case MediaJob.OBJECT_CLEANUP -> {
          if (post.isVideo()) {
            storage.discardVideo(post.getId());
          } else {
            storage.discard(post.getId());
          }
        }
        default -> throw new IllegalStateException("Invalid media operation");
      }
      return true;
    } catch (RuntimeException e) {
      LOG.debug(
          "Media job failed operation={} postId={} cause={}",
          work.operation(),
          post.getId(),
          e.getClass().getSimpleName());
      return false;
    }
  }

  private void settle(Work work, boolean success) {
    tx.executeWithoutResult(
        status -> {
          Post post = posts.lockById(work.post().getId()).orElse(null);
          MediaJob job = jobs.lockById(work.jobId()).orElse(null);
          // Mã thuê đã đổi nghĩa là ta làm quá lâu và worker khác đã nhận: bỏ qua kết quả này.
          if (job == null || !Objects.equals(job.getLease(), work.lease())) {
            return;
          }
          if (post == null) {
            job.complete();
            return;
          }
          if (work.isIndex() && post.isDeleted()) {
            // Bài bị xóa trong lúc đang đánh chỉ mục: việc xóa có thể đã chạy xong trước, xóa lại.
            queue.enqueue(post, MediaJob.DELETE_INDEX);
            job.complete();
            return;
          }
          if (success) {
            job.complete();
            if (work.isIndex()) {
              post.indexStatus(Post.INDEX_READY);
            }
            return;
          }
          job.retry();
          if (work.isIndex()) {
            post.indexStatus(Post.INDEX_FAILED);
            // Đánh chỉ mục thì bỏ cuộc sau vài lần; riêng việc xóa dữ liệu phải thử tới khi được.
            if (job.getAttempts() >= MAX_INDEX_ATTEMPTS) {
              job.complete();
            }
          }
        });
  }
}
