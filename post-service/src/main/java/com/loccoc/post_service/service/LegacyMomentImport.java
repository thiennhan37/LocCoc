package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.CreatePostRequest;
import com.loccoc.post_service.entity.MediaJob;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.repository.PostRepository;
import java.sql.Connection;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.util.Arrays;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.json.JsonMapper;

/**
 * Chuyển từng moment của hệ thống cũ sang post-service.
 *
 * <p>Nguồn (database và S3 cũ) luôn chỉ đọc. Chạy lại nhiều lần vẫn an toàn: bản ghi đã chuyển đúng
 * thì bỏ qua, bản ghi dở dang thì làm tiếp, còn nếu có xung đột thì dừng lại chứ không ghi đè.
 */
@Service
public class LegacyMomentImport {

  /**
   * Một dòng trong bảng moments cũ.
   *
   * <p>Không đổi tên, thứ tự hay thêm trường: dấu vân tay được tính từ JSON của record này, đổi đi
   * thì các bản ghi đã chuyển trước đây sẽ bị coi là xung đột.
   */
  public record Source(
      UUID id,
      UUID owner,
      UUID asset,
      int version,
      String state,
      String caption,
      List<String> tags,
      Instant captured,
      UUID album,
      String place,
      String key,
      String checksum,
      Instant created) {}

  /** Cách đọc ảnh từ kho cũ. */
  public interface SourceImages {
    byte[] read(String key);
  }

  /** Số bản ghi đã kiểm tra, đã sao chép và đã có sẵn từ trước. */
  public record Result(long checked, long copied, long identical) {}

  private static final String IDENTICAL = "identical";
  private static final String WOULD_COPY = "would_copy";
  private static final String COPIED = "copied";

  private static final String SELECT_MOMENTS =
      """
      select id, owner_id, asset_id, asset_version, state, caption, tags, captured_at,
             album_id, place, object_key, checksum, created_at
      from moments
      order by created_at, id
      """;

  private final PostRepository posts;
  private final PostAccounts accounts;
  private final PhotoStorage storage;
  private final MomentImages images;
  private final MediaJobs jobs;
  private final TransactionTemplate tx;
  private final JsonMapper json = JsonMapper.builder().build();

  public LegacyMomentImport(
      PostRepository posts,
      PostAccounts accounts,
      PhotoStorage storage,
      MomentImages images,
      MediaJobs jobs,
      PlatformTransactionManager manager) {
    this.posts = posts;
    this.accounts = accounts;
    this.storage = storage;
    this.images = images;
    this.jobs = jobs;
    this.tx = new TransactionTemplate(manager);
  }

  /** Duyệt toàn bộ dữ liệu cũ. {@code apply = false} nghĩa là chỉ kiểm tra, không ghi gì. */
  public Result run(Connection source, SourceImages sourceImages, boolean apply)
      throws SQLException {
    source.setReadOnly(true);
    source.setAutoCommit(false);
    try {
      Result result = importMoments(source, sourceImages, apply);
      importDeletedAccounts(source, apply);
      return result;
    } finally {
      source.rollback();
    }
  }

  /**
   * Chuyển một bản ghi.
   *
   * @return "identical" nếu đã có sẵn, "would_copy" nếu chỉ chạy thử, "copied" nếu vừa chuyển xong
   */
  public String migrate(Source source, SourceImages sourceImages, boolean apply) {
    requireValidMetadata(source);
    // Dấu vân tay giúp phân biệt "đã chuyển đúng bản ghi này" với "tình cờ trùng id".
    String fingerprint = Hashes.sha256(json.writeValueAsBytes(source));
    Optional<Post> existing = posts.findById(source.id());
    if (existing.isPresent() && !fingerprint.equals(existing.get().getLegacySourceHash())) {
      throw new IllegalStateException(
          "Legacy ID collision; stop and resolve before importing");
    }
    if (isDeleted(source) && existing.map(Post::isDeleted).orElse(false)) {
      return IDENTICAL;
    }

    PhotoDecoder.Photo photo = null;
    if (isActive(source)) {
      photo = readSourcePhoto(source, sourceImages);
      if (existing.isPresent() && existing.get().isActive()) {
        requireStoredCopyMatches(source.id(), photo);
        return IDENTICAL;
      }
      if (existing.isPresent() && existing.get().isDeleted()) {
        throw new IllegalStateException("Destination deleted after migration; never resurrect");
      }
    }
    if (!apply) {
      return WOULD_COPY;
    }

    accounts.ensure(source.owner());
    // Hai transaction riêng: lưu bản nháp trước, để nếu chết giữa chừng thì không có file "mồ côi".
    saveDraft(source, fingerprint, photo);
    finishImport(source, fingerprint, photo);
    return COPIED;
  }

  private Result importMoments(Connection source, SourceImages sourceImages, boolean apply)
      throws SQLException {
    long checked = 0;
    long copied = 0;
    long identical = 0;
    try (var statement = source.prepareStatement(SELECT_MOMENTS)) {
      // Đọc từng khối 100 dòng thay vì nạp cả bảng vào bộ nhớ.
      statement.setFetchSize(100);
      try (var rows = statement.executeQuery()) {
        while (rows.next()) {
          String outcome = migrate(toSource(rows), sourceImages, apply);
          checked++;
          if (outcome.equals(COPIED)) {
            copied++;
          }
          if (outcome.equals(IDENTICAL)) {
            identical++;
          }
        }
      }
    }
    return new Result(checked, copied, identical);
  }

  /** Giữ lại dấu "tài khoản đã xóa", kể cả với những người không còn moment nào. */
  private void importDeletedAccounts(Connection source, boolean apply) throws SQLException {
    try (var statement =
            source.prepareStatement("select owner_id,version from moment_deleted_accounts");
        var rows = statement.executeQuery()) {
      while (rows.next()) {
        if (apply) {
          accounts.delete(rows.getObject("owner_id", UUID.class), rows.getLong("version"));
        }
      }
    }
  }

  private static Source toSource(ResultSet row) throws SQLException {
    return new Source(
        row.getObject("id", UUID.class),
        row.getObject("owner_id", UUID.class),
        row.getObject("asset_id", UUID.class),
        row.getInt("asset_version"),
        row.getString("state"),
        row.getString("caption"),
        Arrays.asList((String[]) row.getArray("tags").getArray()),
        row.getTimestamp("captured_at").toInstant(),
        row.getObject("album_id", UUID.class),
        row.getString("place"),
        row.getString("object_key"),
        row.getString("checksum"),
        row.getTimestamp("created_at").toInstant());
  }

  private static boolean isActive(Source source) {
    return source.state().equals(Post.ACTIVE);
  }

  private static boolean isDeleted(Source source) {
    return source.state().equals(Post.DELETED);
  }

  private static void requireValidMetadata(Source source) {
    boolean validTags =
        source.tags().size() <= 20
            && source.tags().stream().allMatch(tag -> tag != null && tag.length() <= 50);
    boolean valid =
        Set.of(Post.DRAFT, Post.ACTIVE, Post.DELETED).contains(source.state())
            && source.version() >= 1
            && source.caption().length() <= 1000
            && validTags
            && (source.place() == null || source.place().length() <= 120);
    if (!valid) {
      throw new IllegalArgumentException("Invalid legacy metadata");
    }
  }

  private PhotoDecoder.Photo readSourcePhoto(Source source, SourceImages sourceImages) {
    byte[] raw = sourceImages.read(source.key());
    if (source.checksum() == null || !source.checksum().equals(Hashes.sha256(raw))) {
      throw new IllegalStateException("Legacy object checksum mismatch");
    }
    return images.normalize(raw, "image/jpeg");
  }

  private void requireStoredCopyMatches(UUID id, PhotoDecoder.Photo photo) {
    if (!Arrays.equals(storage.read(id), photo.bytes())) {
      throw new IllegalStateException("Destination checksum mismatch");
    }
  }

  private void requireSameSource(Post post, String fingerprint) {
    if (!fingerprint.equals(post.getLegacySourceHash())) {
      throw new IllegalStateException("Legacy ID collision");
    }
  }

  private void saveDraft(Source source, String fingerprint, PhotoDecoder.Photo photo) {
    tx.executeWithoutResult(
        status -> {
          accounts.lockForImport(source.owner(), isDeleted(source));
          // Lần chạy trước có thể đã lưu bản nháp rồi mới bị ngắt.
          Optional<Post> found = posts.findById(source.id());
          if (found.isPresent()) {
            requireSameSource(found.get(), fingerprint);
            return;
          }
          var request =
              new CreatePostRequest(
                  source.owner(),
                  PhotoPostService.mediaKey(source.id()),
                  (int) Post.PHOTO,
                  null,
                  source.caption(),
                  null,
                  null);
          Post post = Post.create(source.id(), request);
          post.draft(
              Post.PRIVATE,
              source.captured(),
              source.album(),
              source.place(),
              json.writeValueAsString(source.tags()));
          post.importIdentity(source.asset(), source.version(), source.created(), fingerprint);
          if (photo != null) {
            post.reserve(Hashes.sha256(photo.bytes()));
          }
          posts.saveAndFlush(post);
        });
  }

  private void finishImport(Source source, String fingerprint, PhotoDecoder.Photo photo) {
    tx.executeWithoutResult(
        status -> {
          accounts.lockForImport(source.owner(), isDeleted(source));
          Post post = posts.lockById(source.id()).orElseThrow();
          requireSameSource(post, fingerprint);
          if (isDeleted(source)) {
            post.tombstone();
            jobs.erase(post);
          } else if (photo != null) {
            if (post.isDeleted()) {
              throw new IllegalStateException("Destination deleted; never resurrect");
            }
            storage.save(post.getId(), photo.bytes(), post.getOwnerId(), post.getCaption());
            // Đọc lại để chắc chắn file ở kho mới đúng từng byte.
            requireStoredCopyMatches(post.getId(), photo);
            post.activate(photo.width(), photo.height());
            jobs.enqueue(post, MediaJob.INDEX);
          }
        });
  }
}
