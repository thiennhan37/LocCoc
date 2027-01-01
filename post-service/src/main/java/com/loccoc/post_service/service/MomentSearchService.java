package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.MomentSearch;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.MomentRepository;
import java.time.Instant;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

/**
 * Tìm kiếm trong thư viện cá nhân bằng nhiều cách rồi trộn kết quả:
 *
 * <ul>
 *   <li>Theo chữ: so câu tìm với chú thích, tag và địa điểm.
 *   <li>Theo nội dung ảnh: nhờ ai-service. Nếu AI hỏng thì vẫn trả kết quả tìm theo chữ.
 *   <li>Theo mô tả ảnh do AI viết sẵn; chỉ dùng khi {@code post.search-description-weight > 0}.
 * </ul>
 *
 * <p>Cuối cùng {@link ObjectReranker} đẩy lên trên những ảnh có đủ vật thể được nhắc trong câu tìm.
 */
@Service
public class MomentSearchService {

  private static final Logger LOG = LoggerFactory.getLogger(MomentSearchService.class);

  /**
   * Hằng số của công thức trộn hạng RRF (Reciprocal Rank Fusion): bài đứng hạng r trong một danh
   * sách được cộng 1/(60 + r) điểm. Cách này chỉ dựa vào thứ hạng, nên trộn được hai danh sách có
   * thang điểm khác nhau.
   */
  private static final int RANK_CONSTANT = 60;

  /** Kết quả tìm bằng AI; {@code failureReason} là null nếu thành công. */
  private record SemanticResult(List<MomentAiClient.Hit> hits, String failureReason) {

    boolean available() {
      return failureReason == null;
    }
  }

  private final MomentRepository gallery;
  private final MomentTextSearch textSearch;
  private final MomentAiClient ai;
  private final UserIdentityClient identity;
  private final MomentViews views;
  private final ObjectReranker objectReranker;

  /** Mức đóng góp của mô tả ảnh so với hai cách tìm còn lại, 0 = không dùng. */
  private final double descriptionWeight;

  private final boolean objectRerankEnabled;

  /** Điểm tối thiểu để được hiển thị, chỉ áp dụng cho ảnh đã có mô tả; 0 = không lọc. */
  private final double minFusedScore;

  /** Tài khoản dùng để đo chất lượng tìm kiếm: ghi log chi tiết cho riêng người này. */
  private final String evaluationOwner;

  public MomentSearchService(
      MomentRepository gallery,
      MomentTextSearch textSearch,
      MomentAiClient ai,
      UserIdentityClient identity,
      MomentViews views,
      ObjectReranker objectReranker,
      @Value("${post.search-description-weight:0}") double descriptionWeight,
      @Value("${post.search-object-rerank-enabled:true}") boolean objectRerankEnabled,
      @Value("${post.search-min-fused-score:0}") double minFusedScore,
      @Value("${post.search-evaluation-owner:}") String evaluationOwner) {
    this.gallery = gallery;
    this.textSearch = textSearch;
    this.ai = ai;
    this.identity = identity;
    this.views = views;
    this.objectReranker = objectReranker;
    this.descriptionWeight = descriptionWeight;
    this.objectRerankEnabled = objectRerankEnabled;
    this.minFusedScore = minFusedScore;
    this.evaluationOwner = evaluationOwner;
  }

  public Map<String, Object> search(String token, MomentSearch input) {
    UUID owner = identity.resolve(token);
    MomentSearch query = MomentQuery.resolve(input, Instant.now());
    SemanticResult semantic = searchByAi(owner, query);
    if (!semantic.available() && Boolean.TRUE.equals(input.requireSemantic())) {
      throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
    }
    List<Post> textMatches = textSearch.find(owner, query);

    // Tất cả đều dùng mã ảnh (asset) làm khóa.
    var scores = new HashMap<UUID, Double>();
    var aiVersions = new HashMap<UUID, Integer>();
    var matchedByText = new HashSet<UUID>();
    for (int i = 0; i < textMatches.size(); i++) {
      UUID asset = textMatches.get(i).asset();
      matchedByText.add(asset);
      scores.merge(asset, rankScore(i), Double::sum);
    }
    for (int i = 0; i < semantic.hits().size(); i++) {
      MomentAiClient.Hit hit = semantic.hits().get(i);
      // AI có thể trả về cùng một ảnh nhiều lần: chỉ tính lần có hạng cao nhất.
      if (aiVersions.putIfAbsent(hit.assetId(), hit.assetVersion()) == null) {
        scores.merge(hit.assetId(), rankScore(i), Double::sum);
      }
    }

    List<Post> descriptionMatches =
        descriptionWeight > 0 ? textSearch.find(owner, query, true) : List.of();
    for (int i = 0; i < descriptionMatches.size(); i++) {
      UUID asset = descriptionMatches.get(i).asset();
      matchedByText.add(asset);
      scores.merge(asset, descriptionWeight * rankScore(i), Double::sum);
    }

    // Luôn đọc lại từ database sau khi gọi AI: kết quả của AI không được phép cấp quyền xem hay làm
    // sống lại một ảnh đã xóa.
    List<Post> freshPosts = gallery.search(identity.resolve(token), query, scores.keySet());
    var postsByAsset = new HashMap<UUID, Post>();
    for (Post post : freshPosts) {
      postsByAsset.put(post.asset(), post);
    }
    Set<UUID> tooWeak = findTooWeak(freshPosts, scores, semantic.available());
    List<Post> ordered =
        scores.keySet().stream()
            .filter(asset -> !tooWeak.contains(asset))
            .sorted(
                Comparator.<UUID>comparingDouble(scores::get)
                    .reversed()
                    .thenComparing(UUID::toString))
            .map(postsByAsset::get)
            .filter(Objects::nonNull)
            .filter(
                post ->
                    matchedByText.contains(post.asset())
                        || isIndexedAt(post, aiVersions.get(post.asset())))
            .toList();
    if (semantic.available() && objectRerankEnabled) {
      ordered = objectReranker.rank(query.query(), ordered, scores);
    }
    List<Map<String, Object>> items =
        ordered.stream().limit(query.size()).map(views::toView).toList();

    UUID requestId = UUID.randomUUID();
    if (owner.toString().equals(evaluationOwner)) {
      LOG.info(
          "Moment evaluation request={} available={} vectors={} metadata={} descriptions={}"
              + " scores={} returned={}",
          requestId,
          semantic.available(),
          semantic.hits(),
          textMatches.stream().map(Post::asset).toList(),
          descriptionMatches.stream().map(Post::asset).toList(),
          scores,
          items.stream().map(item -> item.get("id")).toList());
    }
    return toResponse(items, semantic, query, requestId);
  }

  /**
   * Các ảnh có điểm quá thấp nên bị ẩn. Chỉ xét ảnh đã được AI mô tả, vì ngưỡng điểm được đo trên
   * những ảnh có đủ cả ba nguồn điểm.
   */
  private Set<UUID> findTooWeak(
      List<Post> posts, Map<UUID, Double> scores, boolean semanticAvailable) {
    if (!semanticAvailable || descriptionWeight <= 0 || minFusedScore <= 0) {
      return Set.of();
    }
    return textSearch.described(posts).stream()
        .filter(asset -> scores.get(asset) < minFusedScore)
        .collect(Collectors.toSet());
  }

  private SemanticResult searchByAi(UUID owner, MomentSearch query) {
    try {
      return new SemanticResult(ai.search(owner, query), null);
    } catch (MomentAiClient.Unavailable e) {
      return new SemanticResult(List.of(), e.reason());
    } catch (RuntimeException e) {
      return new SemanticResult(List.of(), "SEMANTIC_UNAVAILABLE");
    }
  }

  /** {@code index} bắt đầu từ 0, còn thứ hạng bắt đầu từ 1. */
  private static double rankScore(int index) {
    return 1.0 / (RANK_CONSTANT + index + 1);
  }

  /** Kết quả chỉ do AI tìm ra phải ứng với đúng phiên bản hiện tại của ảnh. */
  private static boolean isIndexedAt(Post post, Integer aiVersion) {
    return Post.INDEX_READY.equals(post.getIndexStatus())
        && Objects.equals(aiVersion, post.getAssetVersion());
  }

  private static Map<String, Object> toResponse(
      List<Map<String, Object>> items,
      SemanticResult semantic,
      MomentSearch query,
      UUID requestId) {
    var filters = new LinkedHashMap<String, Object>();
    filters.put("albumId", query.albumId());
    filters.put("place", query.place());
    filters.put("dateFrom", query.dateFrom());
    filters.put("dateTo", query.dateTo());

    var response = new LinkedHashMap<String, Object>();
    response.put("items", items);
    response.put("mode", semantic.available() ? "hybrid" : "metadata_only");
    response.put("semanticStatus", semantic.available() ? "available" : "unavailable");
    if (!semantic.available()) {
      response.put("reason", semantic.failureReason());
    }
    response.put("appliedFilters", filters);
    response.put("nextCursor", null);
    response.put("requestId", requestId);
    return response;
  }
}
