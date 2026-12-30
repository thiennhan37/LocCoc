package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.CreatePostRequest;
import com.loccoc.post_service.dto.MomentRequest;
import com.loccoc.post_service.dto.MomentSearch;
import com.loccoc.post_service.entity.MediaJob;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.MomentRepository;
import com.loccoc.post_service.repository.PostRepository;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.json.JsonMapper;

/**
 * Quản lý thư viện ảnh cá nhân.
 *
 * <p>Bài của người khác luôn trả về "không tìm thấy" thay vì "không có quyền", để không làm lộ rằng
 * id đó có tồn tại.
 */
@Service
public class MomentService {

  private static final int MAX_LIMIT = 50;

  private final PostRepository posts;
  private final MomentRepository gallery;
  private final MomentSearchService searchService;
  private final MomentViews views;
  private final PhotoStorage storage;
  private final MomentImages images;
  private final UserIdentityClient identity;
  private final MediaJobs jobs;
  private final PostAccounts accounts;
  private final TransactionTemplate tx;
  private final JsonMapper json = JsonMapper.builder().build();

  public MomentService(
      PostRepository posts,
      MomentRepository gallery,
      MomentSearchService searchService,
      MomentViews views,
      PhotoStorage storage,
      MomentImages images,
      UserIdentityClient identity,
      MediaJobs jobs,
      PostAccounts accounts,
      PlatformTransactionManager manager) {
    this.posts = posts;
    this.gallery = gallery;
    this.searchService = searchService;
    this.views = views;
    this.storage = storage;
    this.images = images;
    this.identity = identity;
    this.jobs = jobs;
    this.accounts = accounts;
    this.tx = new TransactionTemplate(manager);
  }

  /** Bước 1: lưu thông tin mô tả ở trạng thái nháp, chưa có ảnh. */
  public Map<String, Object> create(String token, MomentRequest input) {
    UUID owner = identity.resolve(token);
    UUID id = UUID.randomUUID();
    accounts.ensure(owner);

    String caption = input.caption() == null ? "" : input.caption().trim();
    String place = input.place() == null ? null : input.place().trim();
    Instant capturedAt = input.capturedAt() == null ? Instant.now() : input.capturedAt();
    List<String> tags = input.tags() == null ? List.of() : input.tags();

    return tx.execute(
        status -> {
          accounts.reserve(owner);
          var request =
              new CreatePostRequest(
                  owner, PhotoPostService.mediaKey(id), (int) Post.PHOTO, null, caption, null, null);
          Post post = Post.create(id, request);
          post.draft(
              Post.PRIVATE, capturedAt, input.albumId(), place, json.writeValueAsString(tags));
          return views.toView(posts.saveAndFlush(post));
        });
  }

  /**
   * Bước 2: nhận ảnh và kích hoạt moment. Gửi lại đúng ảnh cũ thì trả về kết quả cũ, còn gửi ảnh khác
   * thì báo xung đột.
   */
  public Map<String, Object> upload(String token, UUID id, byte[] raw, String mimeType) {
    UUID owner = identity.resolve(token);
    requireOwned(owner, id);
    accounts.ensure(owner);
    var photo = images.normalize(raw, mimeType);
    String hash = Hashes.sha256(photo.bytes());

    // Lưu mã băm ở một transaction riêng TRƯỚC khi ghi lên S3. Nếu server chết ngay sau khi ghi file,
    // database vẫn biết file đó thuộc về bài nào.
    tx.executeWithoutResult(
        status -> {
          accounts.lock(owner);
          Post post = lockOwned(owner, id);
          boolean differentPhoto =
              post.getUploadHash() != null && !post.getUploadHash().equals(hash);
          if (!Post.PRIVATE.equals(post.getVisibility()) || differentPhoto) {
            throw new AppException(ErrorCode.CONFLICT);
          }
          post.reserve(hash);
        });
    return tx.execute(
        status -> {
          accounts.lock(owner);
          Post post = lockOwned(owner, id);
          if (post.isActive()) {
            return views.toView(post);
          }
          storage.save(id, photo.bytes(), owner, post.getCaption());
          post.activate(photo.width(), photo.height());
          jobs.enqueue(post, MediaJob.INDEX);
          posts.flush();
          return views.toView(post);
        });
  }

  public Map<String, Object> get(String token, UUID id) {
    return views.toView(requireOwned(identity.resolve(token), id));
  }

  /** Ảnh PNG của moment; nếu là video thì trả về tấm thẻ đại diện dạng JPEG. */
  public MediaPayload image(String token, UUID id) {
    Post post = requireOwnedActive(identity.resolve(token), id);
    MediaPayload media =
        post.isVideo()
            ? new MediaPayload(images.videoPreview(post.getDurationMs()), MediaType.IMAGE_JPEG)
            : new MediaPayload(storage.read(id), MediaType.IMAGE_PNG);
    // Kiểm tra lại sau khi đọc file: trong lúc đó bài có thể bị xóa hoặc phiên đăng nhập bị thu hồi.
    requireOwnedActive(identity.resolve(token), id);
    return media;
  }

  public Map<String, Object> list(String token, int limit, String cursorValue) {
    UUID owner = identity.resolve(token);
    if (limit < 1 || limit > MAX_LIMIT) {
      throw new AppException(ErrorCode.INVALID_PARAMETER);
    }
    MomentCursor cursor = MomentCursor.decode(cursorValue);
    // Lấy dư một bài để biết còn trang sau hay không.
    List<Post> rows = gallery.list(owner, cursor.capturedAt(), cursor.id(), limit + 1);
    boolean hasMore = rows.size() > limit;

    var result = new LinkedHashMap<String, Object>();
    result.put("items", rows.stream().limit(limit).map(views::toView).toList());
    result.put("nextCursor", hasMore ? MomentCursor.after(rows.get(limit - 1)).encode() : null);
    return result;
  }

  /** Xóa moment; gọi lại với một moment đã xóa vẫn được coi là thành công. */
  public void remove(String token, UUID id) {
    UUID owner = identity.resolve(token);
    accounts.ensure(owner);
    tx.executeWithoutResult(
        status -> {
          accounts.lock(owner);
          Post post = posts.lockById(id).orElseThrow(MomentService::notFound);
          if (!post.isOwnedBy(owner)) {
            throw notFound();
          }
          if (!post.isDeleted()) {
            post.tombstone();
            jobs.erase(post);
          }
        });
  }

  /** Đánh chỉ mục lại từ đầu. */
  public void retry(String token, UUID id) {
    UUID owner = identity.resolve(token);
    accounts.ensure(owner);
    tx.executeWithoutResult(
        status -> {
          accounts.lock(owner);
          Post post = lockOwned(owner, id);
          if (!post.isActive()) {
            throw notFound();
          }
          if (post.isVideo()) {
            // Video không có bước đánh chỉ mục nên luôn sẵn sàng.
            post.indexStatus(Post.INDEX_READY);
            return;
          }
          post.indexStatus(Post.INDEX_PENDING);
          jobs.enqueue(post, MediaJob.INDEX);
        });
  }

  public Map<String, Object> search(String token, MomentSearch input) {
    return searchService.search(token, input);
  }

  /** Đọc bài (không khóa); báo không tìm thấy nếu đã xóa hoặc thuộc về người khác. */
  private Post requireOwned(UUID owner, UUID id) {
    return checkOwned(posts.findById(id).orElseThrow(MomentService::notFound), owner);
  }

  private Post requireOwnedActive(UUID owner, UUID id) {
    Post post = requireOwned(owner, id);
    if (!post.isActive()) {
      throw notFound();
    }
    return post;
  }

  /** Giống {@link #requireOwned} nhưng khóa bài tới hết transaction. */
  private Post lockOwned(UUID owner, UUID id) {
    return checkOwned(posts.lockById(id).orElseThrow(MomentService::notFound), owner);
  }

  private static Post checkOwned(Post post, UUID owner) {
    if (!post.isOwnedBy(owner) || post.isDeleted()) {
      throw notFound();
    }
    return post;
  }

  private static AppException notFound() {
    return new AppException(ErrorCode.ROUTE_NOT_FOUND);
  }
}
