package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.MomentSearch;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.repository.MomentRepository;
import java.util.Comparator;
import java.util.List;
import java.util.PriorityQueue;
import java.util.UUID;
import org.springframework.stereotype.Service;

/** Tìm theo chữ trong chú thích, tag và địa điểm. */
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

  public MomentTextSearch(MomentRepository gallery) {
    this.gallery = gallery;
  }

  /**
   * Duyệt toàn bộ thư viện và giữ lại những bài khớp nhất.
   *
   * <p>Phải so khớp trong bộ nhớ vì SQL không so được chữ gõ sai. Hàng đợi ưu tiên luôn để bài kém
   * nhất ở đầu, nên khi quá 200 bài chỉ cần bỏ phần tử đầu mà không phải giữ tất cả.
   */
  public List<Post> find(UUID owner, MomentSearch query) {
    var best = new PriorityQueue<Match>(BEST_FIRST.reversed());
    List<Post> page;
    int offset = 0;
    do {
      page = gallery.textPage(owner, query, offset);
      for (Post post : page) {
        double score = score(query.query(), post);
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

  /** Lấy điểm của trường khớp nhất. */
  private static double score(String query, Post post) {
    double caption = MomentTextMatcher.score(query, post.getCaption());
    double tags = MomentTextMatcher.score(query, post.getTagsJson());
    double place = MomentTextMatcher.score(query, post.getPlace());
    return Math.max(caption, Math.max(tags, place));
  }
}
