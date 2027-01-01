package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.MomentSearch;
import com.loccoc.post_service.entity.ImageDescription;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.repository.ImageDescriptionRepository;
import com.loccoc.post_service.repository.MomentRepository;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.PriorityQueue;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.json.JsonMapper;

/** Tìm theo chữ: trong chú thích, tag, địa điểm, hoặc trong phần mô tả ảnh do AI viết. */
@Service
public class MomentTextSearch {

  private static final int MAX_MATCHES = 200;

  private record Match(Post post, double score) {}

  /** Điểm cao đứng trước; bằng điểm thì ảnh mới hơn đứng trước. */
  private static final Comparator<Match> BEST_FIRST =
      Comparator.comparingDouble(Match::score)
          .reversed()
          .thenComparing(match -> match.post().captured(), Comparator.reverseOrder())
          .thenComparing(match -> match.post().getId(), Comparator.reverseOrder());

  private final MomentRepository gallery;
  private final ImageDescriptionRepository descriptions;
  private final JsonMapper json = JsonMapper.builder().build();

  public MomentTextSearch(MomentRepository gallery, ImageDescriptionRepository descriptions) {
    this.gallery = gallery;
    this.descriptions = descriptions;
  }

  /** Tìm trong những gì người dùng tự viết: chú thích, tag và địa điểm. */
  public List<Post> find(UUID owner, MomentSearch query) {
    return find(owner, query, false);
  }

  /**
   * Duyệt toàn bộ thư viện và giữ lại những bài khớp nhất.
   *
   * <p>Phải so khớp trong bộ nhớ vì SQL không so được chữ gõ sai. Hàng đợi ưu tiên luôn để bài kém
   * nhất ở đầu, nên khi quá 200 bài chỉ cần bỏ phần tử đầu mà không phải giữ tất cả.
   *
   * @param visual true = so với mô tả ảnh của AI, bỏ qua các ảnh chưa được mô tả
   */
  public List<Post> find(UUID owner, MomentSearch query, boolean visual) {
    var best = new PriorityQueue<Match>(BEST_FIRST.reversed());
    List<Post> page;
    int offset = 0;
    do {
      page = gallery.textPage(owner, query, offset);
      Map<UUID, VisualLabels> labels = visual ? labelsFor(page) : Map.of();
      for (Post post : page) {
        double score =
            visual
                ? visualScore(query.query(), labels.get(post.asset()))
                : score(query.query(), post);
        if (score > 0) {
          best.add(new Match(post, score));
          if (best.size() > MAX_MATCHES) {
            best.poll();
          }
        }
      }
      offset += MomentRepository.TEXT_PAGE_SIZE;
    } while (page.size() == MomentRepository.TEXT_PAGE_SIZE);
    return best.stream().sorted(BEST_FIRST).map(Match::post).toList();
  }

  /** Mã của những ảnh đã được AI mô tả ở đúng phiên bản hiện tại. */
  public Set<UUID> described(List<Post> posts) {
    return currentDescriptions(posts).stream()
        .map(ImageDescription::getAssetId)
        .collect(Collectors.toSet());
  }

  /** Mô tả của AI cho từng ảnh; ảnh chưa có mô tả thì không xuất hiện trong kết quả. */
  Map<UUID, VisualLabels> labelsFor(List<Post> posts) {
    var labels = new HashMap<UUID, VisualLabels>();
    for (ImageDescription description : currentDescriptions(posts)) {
      try {
        VisualLabels parsed = json.readValue(description.getLabelsJson(), VisualLabels.class);
        if (parsed != null) {
          labels.put(description.getAssetId(), parsed);
        }
      } catch (JacksonException ignored) {
        // Một mô tả cũ bị hỏng không được làm mất kết quả tìm kiếm hợp lệ.
      }
    }
    return labels;
  }

  /** Bỏ các mô tả thuộc về phiên bản cũ của ảnh. */
  private List<ImageDescription> currentDescriptions(List<Post> posts) {
    if (posts.isEmpty()) {
      return List.of();
    }
    var versions = new HashMap<UUID, Integer>();
    for (Post post : posts) {
      versions.put(post.asset(), post.getAssetVersion());
    }
    return descriptions
        .findByAssetIdInAndConfigVersion(versions.keySet(), MediaJobs.DESCRIPTION_VERSION)
        .stream()
        .filter(row -> Objects.equals(versions.get(row.getAssetId()), row.getAssetVersion()))
        .toList();
  }

  private static double visualScore(String query, VisualLabels labels) {
    return labels == null ? 0 : VisualSearch.score(query, labels);
  }

  /** Lấy điểm của trường khớp nhất. */
  private static double score(String query, Post post) {
    double caption = MomentTextMatcher.score(query, post.getCaption());
    double tags = MomentTextMatcher.score(query, post.getTagsJson());
    double place = MomentTextMatcher.score(query, post.getPlace());
    return Math.max(caption, Math.max(tags, place));
  }
}
