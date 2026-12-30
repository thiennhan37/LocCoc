package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.CreatePostRequest;
import com.loccoc.post_service.dto.PhotoPostRequest;
import com.loccoc.post_service.dto.PostResponse;
import com.loccoc.post_service.dto.VideoPostRequest;
import com.loccoc.post_service.entity.MediaJob;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.PostRepository;
import java.util.Arrays;
import java.util.Objects;
import java.util.UUID;
import java.util.function.Consumer;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Đăng ảnh/video cho bạn bè và đọc file media.
 *
 * <p>Mạng di động hay đứt nên client có thể gửi lại cùng một yêu cầu nhiều lần. {@code requestId} do
 * client tạo cũng chính là id của bài, vì vậy gửi lại chỉ trả về bài cũ chứ không tạo bài trùng.
 *
 * <p>Mỗi lần đăng dùng hai transaction:
 *
 * <ol>
 *   <li>{@link #reserveDraft}: lưu bản nháp kèm mã băm của file.
 *   <li>{@link #activate}: ghi file lên S3 rồi chuyển bài sang trạng thái hoạt động.
 * </ol>
 *
 * Nếu server chết giữa chừng, bản nháp còn lại cho biết file nào cần dọn, nên trên S3 không bao giờ
 * có file không rõ chủ.
 */
@Service
public class PhotoPostService {

  /** Nội dung file kèm kiểu dữ liệu để trả về cho client. */
  public record MediaPayload(byte[] bytes, MediaType contentType) {}

  /** Phần chung của một yêu cầu đăng, dùng cho cả ảnh lẫn video. */
  private record Upload(
      UUID postId, UUID owner, short mediaType, String caption, byte[] bytes, String hash) {}

  private final PostRepository repository;
  private final PhotoStorage storage;
  private final PhotoDecoder photoDecoder;
  private final VideoDecoder videoDecoder;
  private final UserIdentityClient identity;
  private final FeedAudienceClient audienceClient;
  private final MediaJobs jobs;
  private final PostAccounts accounts;
  private final MomentImages images;
  private final TransactionTemplate transactions;

  public PhotoPostService(
      PostRepository repository,
      PhotoStorage storage,
      PhotoDecoder photoDecoder,
      VideoDecoder videoDecoder,
      UserIdentityClient identity,
      FeedAudienceClient audienceClient,
      MediaJobs jobs,
      PostAccounts accounts,
      MomentImages images,
      PlatformTransactionManager manager) {
    this.repository = repository;
    this.storage = storage;
    this.photoDecoder = photoDecoder;
    this.videoDecoder = videoDecoder;
    this.identity = identity;
    this.audienceClient = audienceClient;
    this.jobs = jobs;
    this.accounts = accounts;
    this.images = images;
    this.transactions = new TransactionTemplate(manager);
  }

  // ----- Đăng bài -----

  public PostResponse publish(PhotoPostRequest request, String token) {
    UUID owner = resolveOwner(request.ownerId(), token);
    var photo = photoDecoder.decode(request.imageBase64());
    var upload =
        new Upload(
            request.requestId(),
            owner,
            Post.PHOTO,
            request.caption(),
            photo.bytes(),
            digest(photo.bytes()));
    return publish(
        upload,
        post -> {
          storage.save(post.getId(), photo.bytes(), owner, post.getCaption());
          post.activate(photo.width(), photo.height());
          jobs.enqueue(post, MediaJob.INDEX);
        });
  }

  public PostResponse publishVideo(VideoPostRequest request, String token) {
    UUID owner = resolveOwner(request.ownerId(), token);
    var video = videoDecoder.decode(request.videoBase64());
    var upload =
        new Upload(
            request.requestId(),
            owner,
            Post.VIDEO,
            request.caption(),
            video.bytes(),
            digest(video.bytes()));
    return publish(
        upload,
        post -> {
          storage.saveVideo(
              post.getId(), video.bytes(), video.contentType(), owner, post.getCaption());
          post.activateVideo(video.width(), video.height(), video.durationMs());
        });
  }

  private UUID resolveOwner(UUID claimedOwner, String token) {
    UUID owner = identity.resolve(token);
    if (!owner.equals(claimedOwner)) {
      throw new AppException(ErrorCode.ACCESS_DENIED);
    }
    return owner;
  }

  /**
   * @param storeAndActivate phần khác nhau giữa ảnh và video: ghi file rồi kích hoạt bài
   */
  private PostResponse publish(Upload upload, Consumer<Post> storeAndActivate) {
    accounts.ensure(upload.owner());
    if (!repository.existsById(upload.postId())) {
      reserveDraft(upload);
    }
    return activate(upload, storeAndActivate);
  }

  private void reserveDraft(Upload upload) {
    try {
      transactions.executeWithoutResult(
          status -> {
            accounts.lock(upload.owner());
            // Kiểm tra lại sau khi có khóa: một yêu cầu trùng có thể vừa tạo xong bản nháp.
            if (repository.existsById(upload.postId())) {
              return;
            }
            accounts.reserve(upload.owner());
            var request =
                new CreatePostRequest(
                    upload.owner(),
                    mediaKey(upload.postId()),
                    (int) upload.mediaType(),
                    null,
                    upload.caption(),
                    null,
                    null);
            Post post = Post.create(upload.postId(), request);
            post.draft(Post.FRIENDS, post.getCreatedAt(), null, null, "[]");
            post.reserve(upload.hash());
            repository.saveAndFlush(post);
          });
    } catch (DataIntegrityViolationException collision) {
      // Người khác vừa dùng trùng id: bước activate sẽ phát hiện và báo xung đột.
      if (!repository.existsById(upload.postId())) {
        throw collision;
      }
    }
  }

  private PostResponse activate(Upload upload, Consumer<Post> storeAndActivate) {
    return transactions.execute(
        status -> {
          accounts.lock(upload.owner());
          Post post =
              repository
                  .lockById(upload.postId())
                  .orElseThrow(() -> new AppException(ErrorCode.CONFLICT));
          if (!isSameRequest(post, upload)) {
            throw new AppException(ErrorCode.CONFLICT);
          }
          if (post.isActive()) {
            requireSameStoredFile(post, upload);
            return PostResponse.from(post);
          }
          storeAndActivate.accept(post);
          repository.saveAndFlush(post);
          // Nếu commit báo lỗi thì cũng KHÔNG xóa file: có thể commit thật ra đã thành công, và khi đó
          // bài đang hiển thị sẽ mất ảnh. Bản nháp thật sự bị bỏ rơi sẽ do MediaWorker dọn sau.
          return PostResponse.from(post);
        });
  }

  /** Bài đang có trong database có đúng là do chính yêu cầu này tạo ra không? */
  private static boolean isSameRequest(Post post, Upload upload) {
    boolean sameFile =
        post.getUploadHash() == null || post.getUploadHash().equals(upload.hash());
    return !post.isDeleted()
        && post.getMediaType() == upload.mediaType()
        && post.isOwnedBy(upload.owner())
        && Post.FRIENDS.equals(post.getVisibility())
        && Objects.equals(post.getCaption(), upload.caption())
        && post.getMediaKey().equals(mediaKey(post.getId()))
        && sameFile;
  }

  /** Bài cũ chưa có mã băm thì phải so trực tiếp với file đã lưu. */
  private void requireSameStoredFile(Post post, Upload upload) {
    if (post.getUploadHash() != null) {
      return;
    }
    byte[] stored =
        post.isVideo()
            ? storage.readVideo(post.getId()).bytes()
            : storage.read(post.getId());
    if (!Arrays.equals(stored, upload.bytes())) {
      throw new AppException(ErrorCode.CONFLICT);
    }
  }

  // ----- Đọc media -----

  /** {@code preview = true}: trả về JPEG nhẹ (với video là tấm thẻ đại diện) thay cho file gốc. */
  public MediaPayload readMedia(UUID id, String token, boolean preview) {
    Post post = requireReadable(id, token);
    if (!post.getMediaKey().equals(mediaKey(id))) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }
    MediaPayload media = post.isVideo() ? loadVideo(post, preview) : loadPhoto(post, preview);
    // Đọc file có thể mất vài giây. Kiểm tra lại quyền, phòng khi bài vừa bị xóa hoặc vừa bị chặn.
    requireReadable(id, token);
    return media;
  }

  private Post requireReadable(UUID id, String token) {
    var audience = audienceClient.resolve(token);
    Post post =
        repository
            .findById(id)
            .orElseThrow(() -> new AppException(ErrorCode.ROUTE_NOT_FOUND));
    PostAccess.require(post, audience);
    return post;
  }

  private MediaPayload loadPhoto(Post post, boolean preview) {
    byte[] png = storage.read(post.getId());
    return preview
        ? new MediaPayload(images.preview(png), MediaType.IMAGE_JPEG)
        : new MediaPayload(png, MediaType.IMAGE_PNG);
  }

  private MediaPayload loadVideo(Post post, boolean preview) {
    if (preview) {
      return new MediaPayload(images.videoPreview(post.getDurationMs()), MediaType.IMAGE_JPEG);
    }
    var video = storage.readVideo(post.getId());
    return new MediaPayload(video.bytes(), MediaType.parseMediaType(video.contentType()));
  }

  // ----- Tiện ích dùng chung -----

  /** Đường dẫn chuẩn để tải media của một bài. */
  public static String mediaKey(UUID id) {
    return "/posts/media/" + id;
  }

  /** Mã băm SHA-256 của nội dung file. */
  public static String digest(byte[] bytes) {
    return Hashes.sha256(bytes);
  }
}
