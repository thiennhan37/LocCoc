package com.loccoc.post_service.repository;

import com.loccoc.post_service.dto.FeedItem;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.service.FeedAudienceClient.Audience;
import com.loccoc.post_service.service.FeedAudienceClient.Author;
import com.loccoc.post_service.service.FeedCursor;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * Truy vấn bảng tin.
 *
 * <p>Phân trang theo con trỏ (keyset): trang sau lấy các bài đứng ngay sau bài cuối của trang trước,
 * thay vì dùng OFFSET. Cách này vẫn nhanh khi bảng lớn và không bị lặp/sót bài khi có bài mới.
 *
 * <p>{@code snapshot} là thời điểm mở trang đầu tiên; các bài tạo sau đó không chen vào giữa lúc
 * đang cuộn.
 */
@Repository
public class FeedRepository {

  /** Phần chung: bài còn hoạt động mà người xem được phép thấy, kèm trạng thái đã xem. */
  private static final String VISIBLE_POSTS =
      """
      SELECT p.*, coalesce(p.captured_at, p.created_at) AS feed_at,
             CASE WHEN v.seen_at IS NOT NULL THEN 1 ELSE 0 END AS already_seen
      FROM moments p
      LEFT JOIN post_views v ON v.post_id = p.id AND v.viewer_id = :viewer
      WHERE p.deleted_at IS NULL
        AND p.state = 'active'
        AND (p.owner_id = :viewer OR p.visibility = 'FRIENDS')
        AND p.created_at <= :snapshot
      """;

  private final NamedParameterJdbcTemplate jdbc;

  public FeedRepository(NamedParameterJdbcTemplate jdbc) {
    this.jdbc = jdbc;
  }

  /** Bài của một người, xếp theo thời điểm đăng. */
  public List<FeedItem> authorPage(
      Audience audience, UUID owner, Instant snapshot, FeedCursor cursor, int limit) {
    var params = commonParams(audience, snapshot, limit);
    params.put("owner", owner);
    String sql = VISIBLE_POSTS + " AND p.owner_id = :owner";
    if (cursor != null) {
      // Ở trang của một người, con trỏ chứa createdAt thay cho capturedAt (xem FeedService).
      params.put("created", Timestamp.from(cursor.capturedAt()));
      params.put("id", cursor.id());
      sql += " AND (p.created_at, p.id) < (:created, :id)";
    }
    sql += " ORDER BY p.created_at DESC, p.id DESC LIMIT :limit";
    return query(sql, params, audience);
  }

  /** Bài của bản thân và tất cả bạn bè, xếp theo thời điểm chụp. */
  public List<FeedItem> page(Audience audience, Instant snapshot, FeedCursor cursor, int limit) {
    var params = commonParams(audience, snapshot, limit);
    params.put("authors", audience.authors().keySet());
    String sql = VISIBLE_POSTS + " AND p.owner_id IN (:authors)";
    if (cursor != null) {
      params.put("captured", Timestamp.from(cursor.capturedAt()));
      params.put("id", cursor.id());
      sql +=
          """
           AND (coalesce(p.captured_at, p.created_at) < :captured
                OR (coalesce(p.captured_at, p.created_at) = :captured AND p.id < :id))
          """;
    }
    sql += " ORDER BY coalesce(p.captured_at, p.created_at) DESC, p.id DESC LIMIT :limit";
    return query(sql, params, audience);
  }

  private Map<String, Object> commonParams(Audience audience, Instant snapshot, int limit) {
    var params = new HashMap<String, Object>();
    params.put("viewer", audience.viewerId());
    params.put("snapshot", Timestamp.from(snapshot));
    params.put("limit", limit);
    return params;
  }

  private List<FeedItem> query(String sql, Map<String, Object> params, Audience audience) {
    return jdbc.query(sql, params, (row, rowNumber) -> toFeedItem(row, audience));
  }

  private FeedItem toFeedItem(ResultSet row, Audience audience) throws SQLException {
    UUID owner = row.getObject("owner_id", UUID.class);
    return new FeedItem(
        row.getObject("id", UUID.class),
        owner,
        row.getString("media_key"),
        row.getShort("media_type"),
        row.getString("caption"),
        row.getTimestamp("created_at").toInstant(),
        row.getTimestamp("feed_at").toInstant(),
        displayName(audience.authors().get(owner)),
        owner.equals(audience.viewerId()),
        row.getInt("already_seen") == 1,
        0,
        row.getObject("duration_ms", Integer.class),
        Post.FRIENDS.equals(row.getString("visibility")),
        0);
  }

  /** Người chưa đặt tên hiển thị thì dùng username. */
  private static String displayName(Author author) {
    String name = author.displayName();
    return name == null || name.isBlank() ? author.username() : name;
  }
}
