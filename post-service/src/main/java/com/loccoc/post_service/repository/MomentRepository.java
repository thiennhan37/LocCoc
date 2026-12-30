package com.loccoc.post_service.repository;

import com.loccoc.post_service.dto.MomentSearch;
import com.loccoc.post_service.entity.Post;
import jakarta.persistence.EntityManager;
import java.time.Instant;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Repository;

/**
 * Truy vấn thư viện cá nhân. Điều kiện thay đổi theo bộ lọc nên câu JPQL được ghép lúc chạy; dữ liệu
 * của người dùng luôn truyền qua tham số, không nối thẳng vào câu truy vấn.
 */
@Repository
public class MomentRepository {

  /** Số dòng mỗi lượt khi duyệt toàn bộ thư viện để so khớp chữ. */
  public static final int TEXT_PAGE_SIZE = 200;

  private static final int MAX_SEARCH_RESULTS = 400;

  private static final String CAPTURED_AT = "coalesce(p.capturedAt, p.createdAt)";
  private static final String NEWEST_FIRST = " order by " + CAPTURED_AT + " desc, p.id desc";

  /** Bài còn hoạt động của một người, và file media do chính post-service quản lý. */
  private static final String OWNED_MEDIA =
      """
      select p from Post p
      where p.ownerId = :owner
        and p.deletedAt is null
        and p.state = 'active'
        and p.mediaType in (0, 1)
        and p.mediaKey = concat('/posts/media/', cast(p.id as string))
      """;

  private final EntityManager em;

  public MomentRepository(EntityManager em) {
    this.em = em;
  }

  /** Một trang của thư viện; {@code before} và {@code id} là vị trí bài cuối của trang trước. */
  public List<Post> list(UUID owner, Instant before, UUID id, int limit) {
    var jpql = new StringBuilder(OWNED_MEDIA);
    var params = new HashMap<String, Object>();
    if (before != null) {
      jpql.append(" and (" + CAPTURED_AT + " < :before");
      jpql.append(" or (" + CAPTURED_AT + " = :before and p.id < :id))");
      params.put("before", before);
      params.put("id", id);
    }
    return run(jpql, owner, params, 0, limit);
  }

  /** Lấy lần lượt từng khối bài thỏa bộ lọc để so khớp chữ trong bộ nhớ. */
  public List<Post> textPage(UUID owner, MomentSearch filter, int offset) {
    return search(owner, filter, null, offset, TEXT_PAGE_SIZE);
  }

  /** Lấy các bài ứng với danh sách mã ảnh, vẫn áp dụng đầy đủ bộ lọc và quyền sở hữu. */
  public List<Post> search(UUID owner, MomentSearch filter, Collection<UUID> assets) {
    return assets.isEmpty() ? List.of() : search(owner, filter, assets, 0, MAX_SEARCH_RESULTS);
  }

  private List<Post> search(
      UUID owner, MomentSearch filter, Collection<UUID> assets, int offset, int limit) {
    var jpql = new StringBuilder(OWNED_MEDIA);
    var params = new HashMap<String, Object>();
    if (filter.albumId() != null) {
      jpql.append(" and p.albumId = :album");
      params.put("album", filter.albumId());
    }
    if (filter.place() != null && !filter.place().isBlank()) {
      jpql.append(" and lower(p.place) = :place");
      params.put("place", filter.place().trim().toLowerCase(Locale.ROOT));
    }
    if (filter.dateFrom() != null) {
      jpql.append(" and " + CAPTURED_AT + " >= :from");
      params.put("from", filter.dateFrom());
    }
    if (filter.dateTo() != null) {
      jpql.append(" and " + CAPTURED_AT + " <= :to");
      params.put("to", filter.dateTo());
    }
    if (assets != null) {
      jpql.append(" and coalesce(p.assetId, p.id) in :assets");
      params.put("assets", assets);
    }
    return run(jpql, owner, params, offset, limit);
  }

  private List<Post> run(
      StringBuilder jpql, UUID owner, Map<String, Object> params, int offset, int limit) {
    var query = em.createQuery(jpql.append(NEWEST_FIRST).toString(), Post.class);
    query.setParameter("owner", owner);
    params.forEach(query::setParameter);
    return query.setFirstResult(offset).setMaxResults(limit).getResultList();
  }
}
