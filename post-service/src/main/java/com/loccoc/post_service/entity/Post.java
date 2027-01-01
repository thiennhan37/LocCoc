package com.loccoc.post_service.entity;

import com.loccoc.post_service.dto.CreatePostRequest;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;
import lombok.Getter;
import org.hibernate.annotations.ColumnDefault;

/**
 * Một bài đăng. Bài chia sẻ với bạn bè và moment riêng tư dùng chung bảng {@code moments}, phân biệt
 * bằng {@code visibility}.
 *
 * <p>Vòng đời: {@code draft} (đã giữ chỗ, chưa có file) -> {@code active} (đã có file) -> {@code
 * deleted} (đã xóa mềm, file được dọn sau).
 */
@Entity
@Table(
    name = "moments",
    indexes = {
      @Index(name = "idx_moments_owner", columnList = "owner_id,created_at"),
      @Index(
          name = "idx_moments_owner_active_page",
          columnList = "owner_id,deleted_at,created_at DESC,id DESC")
    })
@Getter
public class Post {

  public static final short PHOTO = 0;
  public static final short VIDEO = 1;

  public static final String DRAFT = "draft";
  public static final String ACTIVE = "active";
  public static final String DELETED = "deleted";

  public static final String FRIENDS = "FRIENDS";
  public static final String PRIVATE = "PRIVATE";

  public static final String INDEX_PENDING = "pending";
  public static final String INDEX_READY = "ready";
  public static final String INDEX_FAILED = "failed";

  @Id private UUID id;

  @Column(name = "owner_id", nullable = false)
  private UUID ownerId;

  @Column(name = "media_key", nullable = false, length = 500)
  private String mediaKey;

  /** {@link #PHOTO} hoặc {@link #VIDEO}. */
  @Column(name = "media_type", nullable = false)
  private short mediaType;

  @Column(name = "thumb_key", length = 500)
  private String thumbKey;

  @Column(length = 1000)
  private String caption;

  private Integer width;
  private Integer height;

  /** Chỉ có ở video. */
  @Column(name = "duration_ms")
  private Integer durationMs;

  @Column(name = "created_at", nullable = false, updatable = false)
  private Instant createdAt;

  /** Khác null nghĩa là đã xóa. */
  @Column(name = "deleted_at")
  private Instant deletedAt;

  @Column(nullable = false, length = 16)
  @ColumnDefault("'FRIENDS'")
  private String visibility = FRIENDS;

  @Column(nullable = false, length = 16)
  @ColumnDefault("'active'")
  private String state = ACTIVE;

  /** Tiến độ đánh chỉ mục cho tìm kiếm bằng AI. */
  @Column(name = "index_status", nullable = false, length = 16)
  @ColumnDefault("'pending'")
  private String indexStatus = INDEX_PENDING;

  /** Mã của ảnh bên ai-service. Khác {@code id} đối với dữ liệu chuyển từ hệ thống cũ. */
  @Column(name = "asset_id")
  private UUID assetId;

  @Column(name = "asset_version", nullable = false)
  @ColumnDefault("1")
  private int assetVersion = 1;

  @Column(name = "captured_at")
  private Instant capturedAt;

  @Column(name = "album_id")
  private UUID albumId;

  @Column(length = 120)
  private String place;

  /** Danh sách tag ở dạng mảng JSON. */
  @Column(name = "tags_json", length = 4000)
  private String tagsJson = "[]";

  /** SHA-256 của file đã đăng ký; nhờ đó nhận ra một lần gửi lại có đúng là cùng file không. */
  @Column(name = "upload_hash", length = 64)
  private String uploadHash;

  /** Dấu vân tay của bản ghi gốc, chỉ có ở dữ liệu chuyển từ hệ thống cũ. */
  @Column(name = "legacy_source_hash", length = 64)
  private String legacySourceHash;

  protected Post() {}

  public static Post create(CreatePostRequest request) {
    return create(UUID.randomUUID(), request);
  }

  public static Post create(UUID id, CreatePostRequest request) {
    Post post = new Post();
    post.id = id;
    post.assetId = id;
    post.ownerId = request.ownerId();
    post.mediaKey = request.mediaKey();
    post.mediaType = request.mediaType().shortValue();
    post.thumbKey = request.thumbKey();
    post.caption = request.caption();
    post.width = request.width();
    post.height = request.height();
    post.createdAt = Instant.now();
    return post;
  }

  // ----- Chuyển trạng thái -----

  /** Chuyển thành bản nháp: đã giữ chỗ trong database nhưng chưa có file. */
  public void draft(
      String visibility, Instant capturedAt, UUID albumId, String place, String tagsJson) {
    this.state = DRAFT;
    this.visibility = visibility;
    this.capturedAt = capturedAt;
    this.albumId = albumId;
    this.place = place;
    this.tagsJson = tagsJson;
  }

  /** Ghi lại file nào sắp được tải lên cho bài này. */
  public void reserve(String hash) {
    this.uploadHash = hash;
  }

  /** Ảnh đã lưu xong; còn phải chờ đánh chỉ mục. */
  public void activate(int width, int height) {
    this.state = ACTIVE;
    this.width = width;
    this.height = height;
    this.indexStatus = INDEX_PENDING;
  }

  /** Video đã lưu xong; video không được đánh chỉ mục nên coi như sẵn sàng luôn. */
  public void activateVideo(int width, int height, int durationMs) {
    this.state = ACTIVE;
    this.width = width;
    this.height = height;
    this.durationMs = durationMs;
    this.indexStatus = INDEX_READY;
  }

  /** Xóa mềm: ẩn khỏi mọi nơi ngay lập tức, file thật được dọn bằng {@link MediaJob}. */
  public void tombstone() {
    if (deletedAt == null) {
      deletedAt = Instant.now();
    }
    state = DELETED;
  }

  public void indexStatus(String value) {
    indexStatus = value;
  }

  /** Giữ nguyên định danh của dữ liệu chuyển từ hệ thống cũ. */
  public void importIdentity(UUID asset, int version, Instant created, String sourceHash) {
    this.assetId = asset;
    this.assetVersion = version;
    this.createdAt = created;
    this.legacySourceHash = sourceHash;
  }

  // ----- Truy vấn -----

  public boolean isPhoto() {
    return mediaType == PHOTO;
  }

  public boolean isVideo() {
    return mediaType == VIDEO;
  }

  public boolean isDraft() {
    return DRAFT.equals(state);
  }

  public boolean isActive() {
    return ACTIVE.equals(state);
  }

  public boolean isDeleted() {
    return deletedAt != null;
  }

  public boolean isOwnedBy(UUID userId) {
    return ownerId.equals(userId);
  }

  /** Mã ảnh bên ai-service; bản ghi cũ chưa có asset_id thì dùng id. */
  public UUID asset() {
    return assetId == null ? id : assetId;
  }

  /** Thời điểm chụp, nếu không có thì lấy thời điểm tạo. */
  public Instant captured() {
    return capturedAt == null ? createdAt : capturedAt;
  }
}
