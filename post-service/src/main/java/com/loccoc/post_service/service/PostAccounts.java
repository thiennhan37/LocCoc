package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.entity.PostAccount;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.CommentReviewRequestRepository;
import com.loccoc.post_service.repository.PostAccountRepository;
import com.loccoc.post_service.repository.PostCommentRepository;
import com.loccoc.post_service.repository.PostRepository;
import java.time.Instant;
import java.util.UUID;
import org.springframework.core.env.Environment;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Quản lý hạn mức đăng bài và trạng thái đã xóa của từng tài khoản.
 *
 * <p>Cách dùng: gọi {@link #ensure} trước, rồi trong transaction ghi dữ liệu thì gọi {@link #lock}
 * hoặc {@link #reserve}. Khóa dòng tài khoản khiến các thao tác của cùng một người chạy lần lượt,
 * nên hạn mức không bị vượt và không bài nào lọt vào sau khi tài khoản đã xóa.
 */
@Service
public class PostAccounts {

  private static final int SECONDS_PER_HOUR = 3600;

  private final PostAccountRepository accounts;
  private final PostRepository posts;
  private final PostCommentRepository comments;
  private final CommentReviewRequestRepository commentReviewRequests;
  private final MediaJobs jobs;
  private final TransactionTemplate newTransaction;
  private final int maxPosts;
  private final int uploadsPerHour;

  public PostAccounts(
      PostAccountRepository accounts,
      PostRepository posts,
      PostCommentRepository comments,
      CommentReviewRequestRepository commentReviewRequests,
      MediaJobs jobs,
      PlatformTransactionManager manager,
      Environment env) {
    this.maxPosts = env.getProperty("post.max-per-owner", Integer.class, 1000);
    this.uploadsPerHour = env.getProperty("post.uploads-per-hour", Integer.class, 30);
    if (maxPosts < 1 || maxPosts > 100_000 || uploadsPerHour < 1 || uploadsPerHour > 1000) {
      throw new IllegalArgumentException("Invalid post limits");
    }
    this.accounts = accounts;
    this.posts = posts;
    this.comments = comments;
    this.commentReviewRequests = commentReviewRequests;
    this.jobs = jobs;
    this.newTransaction = new TransactionTemplate(manager);
    // REQUIRES_NEW: commit riêng, không phụ thuộc vào transaction của nơi gọi.
    this.newTransaction.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
  }

  /** Tạo dòng tài khoản nếu chưa có, vì phải có dòng thì mới khóa được. */
  public void ensure(UUID owner) {
    if (accounts.existsById(owner)) {
      return;
    }
    try {
      newTransaction.executeWithoutResult(
          status -> accounts.saveAndFlush(new PostAccount(owner)));
    } catch (DataIntegrityViolationException race) {
      // Một request khác vừa tạo trước: kết quả vẫn đúng như mong muốn.
      if (!accounts.existsById(owner)) {
        throw race;
      }
    }
  }

  /** Khóa tài khoản tới hết transaction hiện tại; từ chối nếu tài khoản đã bị xóa. */
  public PostAccount lock(UUID owner) {
    PostAccount account = lockRow(owner);
    if (account.isDeleted()) {
      throw new AppException(ErrorCode.ACCESS_DENIED);
    }
    return account;
  }

  /** Giống {@link #lock}, nhưng vẫn cho chuyển sang các bản ghi vốn đã xóa ở hệ thống cũ. */
  public void lockForImport(UUID owner, boolean tombstone) {
    PostAccount account = lockRow(owner);
    if (account.isDeleted() && !tombstone) {
      throw new AppException(ErrorCode.ACCESS_DENIED);
    }
  }

  /** Khóa tài khoản và trừ một lượt đăng; báo lỗi nếu hết lượt hoặc đã có quá nhiều bài. */
  public void reserve(UUID owner) {
    PostAccount account = lock(owner);
    long currentHour = Instant.now().getEpochSecond() / SECONDS_PER_HOUR;
    if (posts.countByOwnerIdAndDeletedAtIsNull(owner) >= maxPosts
        || !account.consumeUpload(currentHour, uploadsPerHour)) {
      throw new AppException(ErrorCode.TOO_MANY_REQUESTS);
    }
  }

  /** Đánh dấu tài khoản đã xóa, xóa toàn bộ bài và bình luận. Gọi nhiều lần cũng cho kết quả như nhau. */
  public void delete(UUID owner, long version) {
    ensure(owner);
    newTransaction.executeWithoutResult(
        status -> {
          accounts.lockById(owner).orElseThrow().delete(version);
          for (Post post : posts.findByOwnerIdAndDeletedAtIsNull(owner)) {
            Post locked = posts.lockById(post.getId()).orElseThrow();
            if (!locked.isDeleted()) {
              locked.tombstone();
              jobs.erase(locked);
            }
          }
          commentReviewRequests.eraseAuthor(owner);
          comments.eraseAuthorContent(owner, Instant.now());
        });
  }

  private PostAccount lockRow(UUID owner) {
    return accounts
        .lockById(owner)
        .orElseThrow(() -> new AppException(ErrorCode.SERVICE_UNAVAILABLE));
  }
}
