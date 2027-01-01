package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.FeedItem;
import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.entity.PostView;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.FeedRepository;
import com.loccoc.post_service.repository.PostCommentRepository;
import com.loccoc.post_service.repository.PostRepository;
import com.loccoc.post_service.repository.PostViewRepository;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.HashMap;
import java.util.List;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/** Lấy bảng tin theo trang và đánh dấu bài đã xem. */
@Service
public class FeedService {

  /**
   * @param nextCursor con trỏ để lấy trang sau, null nếu đã hết bài
   */
  public record Page(List<FeedItem> data, String nextCursor) {}

  private static final int MAX_LIMIT = 50;

  private final FeedAudienceClient audienceClient;
  private final FeedRepository feed;
  private final PostCommentRepository comments;
  private final PostRepository posts;
  private final PostViewRepository views;
  private final TransactionTemplate transactions;

  public FeedService(
      FeedAudienceClient audienceClient,
      FeedRepository feed,
      PostRepository posts,
      PostViewRepository views,
      PostCommentRepository comments,
      PlatformTransactionManager manager) {
    this.audienceClient = audienceClient;
    this.feed = feed;
    this.posts = posts;
    this.views = views;
    this.comments = comments;
    this.transactions = new TransactionTemplate(manager);
  }

  /**
   * @param cursorValue con trỏ của trang trước, null để lấy trang đầu
   * @param ownerId null = bảng tin chung; khác null = chỉ bài của người này
   */
  public Page page(String token, int limit, String cursorValue, UUID ownerId) {
    if (limit < 1 || limit > MAX_LIMIT) {
      throw new AppException(ErrorCode.INVALID_PARAMETER);
    }
    // Cắt về mili giây để giá trị không bị lệch do làm tròn khi so sánh trong database.
    Instant now = Instant.now().truncatedTo(ChronoUnit.MILLIS);
    FeedCursor cursor = decodeCursor(cursorValue, ownerId, now);

    var audience = audienceClient.resolve(token);
    if (ownerId != null && !audience.authors().containsKey(ownerId)) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }

    Instant snapshot = cursor == null ? now : cursor.snapshot();
    // Lấy dư một bài để biết còn trang sau hay không mà không cần thêm câu COUNT.
    List<FeedItem> rows =
        ownerId == null
            ? feed.page(audience, snapshot, cursor, limit + 1)
            : feed.authorPage(audience, ownerId, snapshot, cursor, limit + 1);
    boolean hasMore = rows.size() > limit;
    List<FeedItem> data = List.copyOf(hasMore ? rows.subList(0, limit) : rows);
    String nextCursor = hasMore ? encodeCursor(snapshot, data.getLast(), ownerId) : null;
    return new Page(withCommentCounts(data), nextCursor);
  }

  public void seen(String token, UUID postId) {
    var audience = audienceClient.resolve(token);
    UUID viewer = audience.viewerId();
    transactions.executeWithoutResult(
        status -> {
          // Khóa bài lại để hai lần "đã xem" đồng thời không cùng ghi, và bài không bị xóa giữa chừng.
          var post =
              posts
                  .lockById(postId)
                  .orElseThrow(() -> new AppException(ErrorCode.ROUTE_NOT_FOUND));
          PostAccess.require(post, audience);
          if (!views.existsById(PostView.key(viewer, postId))) {
            views.save(new PostView(viewer, postId, Instant.now()));
          }
        });
  }

  /** Đếm bình luận của cả trang bằng một câu truy vấn, thay vì mỗi bài một câu. */
  private List<FeedItem> withCommentCounts(List<FeedItem> page) {
    List<UUID> postIds = page.stream().filter(FeedItem::canComment).map(FeedItem::id).toList();
    if (postIds.isEmpty()) {
      return page;
    }
    var totals = new HashMap<UUID, Long>();
    comments
        .countVisibleByPostIds(postIds, CommentDisplayLevel.EXPANDED_LEVELS)
        .forEach(count -> totals.put(count.getPostId(), count.getTotal()));
    return page.stream()
        .map(post -> post.withCommentCount(totals.getOrDefault(post.id(), 0L)))
        .toList();
  }

  /** Con trỏ của trang cá nhân có dạng "ownerId:..." nên không dùng lẫn sang người khác được. */
  private static FeedCursor decodeCursor(String value, UUID ownerId, Instant now) {
    if (value == null) {
      return null;
    }
    if (ownerId == null) {
      return FeedCursor.decode(value, now);
    }
    String prefix = ownerId + ":";
    if (!value.startsWith(prefix)) {
      throw new AppException(ErrorCode.INVALID_PARAMETER);
    }
    return FeedCursor.decode(value.substring(prefix.length()), now);
  }

  /** Bảng tin chung xếp theo lúc chụp, trang cá nhân xếp theo lúc đăng: con trỏ phải theo đúng. */
  private static String encodeCursor(Instant snapshot, FeedItem last, UUID ownerId) {
    if (ownerId == null) {
      return new FeedCursor(snapshot, last.capturedAt(), last.id()).encode();
    }
    return ownerId + ":" + new FeedCursor(snapshot, last.createdAt(), last.id()).encode();
  }
}
