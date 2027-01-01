package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.PostReactionSummary;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.entity.PostReaction;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.PostReactionRepository;
import com.loccoc.post_service.repository.PostRepository;
import com.loccoc.post_service.service.FeedAudienceClient.Audience;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/** Xem, thả và gỡ cảm xúc trên một bài. Chủ bài không thể tự thả cảm xúc cho bài của mình. */
@Service
public class PostReactionService {

  public static final List<String> ALLOWED_LIST =
      List.of(
          "💛", "🔥", "😍", "😂", "👏",
          "🥰", "💗", "🫶", "🤩", "😭",
          "😮", "🥺", "😡", "🎉", "👍",
          "💯", "✨", "🙏", "🤭", "😎",
          "😴", "🤔", "🥳", "👀");

  private static final Set<String> ALLOWED = Set.copyOf(ALLOWED_LIST);

  private final FeedAudienceClient audienceClient;
  private final PostRepository posts;
  private final PostReactionRepository reactions;
  private final TransactionTemplate transactions;

  public PostReactionService(
      FeedAudienceClient audienceClient,
      PostRepository posts,
      PostReactionRepository reactions,
      PlatformTransactionManager manager) {
    this.audienceClient = audienceClient;
    this.posts = posts;
    this.reactions = reactions;
    this.transactions = new TransactionTemplate(manager);
  }

  public PostReactionSummary get(String token, UUID postId) {
    var audience = audienceClient.resolve(token);
    return transactions.execute(
        status -> {
          Post post = lockReadable(postId, audience);
          // Chủ bài không có cảm xúc của riêng mình.
          String myReaction =
              post.isOwnedBy(audience.viewerId())
                  ? null
                  : findReaction(audience, postId).map(PostReaction::getEmoji).orElse(null);
          return summarize(post, myReaction);
        });
  }

  public PostReactionSummary set(String token, UUID postId, String emoji) {
    // Xác thực trước rồi mới kiểm tra emoji, để người chưa đăng nhập luôn nhận lỗi 401.
    var audience = audienceClient.resolve(token);
    if (emoji == null || !ALLOWED.contains(emoji)) {
      throw new AppException(ErrorCode.INVALID_PARAMETER);
    }
    return change(audience, postId, emoji);
  }

  public PostReactionSummary remove(String token, UUID postId) {
    return change(audienceClient.resolve(token), postId, null);
  }

  /** {@code emoji = null} nghĩa là gỡ cảm xúc. */
  private PostReactionSummary change(Audience audience, UUID postId, String emoji) {
    return transactions.execute(
        status -> {
          Post post = lockReadable(postId, audience);
          if (post.isOwnedBy(audience.viewerId())) {
            throw new AppException(ErrorCode.ACCESS_DENIED);
          }
          Optional<PostReaction> existing = findReaction(audience, postId);
          if (emoji == null) {
            existing.ifPresent(reactions::delete);
          } else if (existing.isPresent()) {
            existing.get().setEmoji(emoji);
          } else {
            reactions.save(new PostReaction(audience.viewerId(), postId, emoji));
          }
          // Đẩy thay đổi xuống database ngay để câu đếm bên dưới tính cả thay đổi này.
          reactions.flush();
          return summarize(post, emoji);
        });
  }

  /** Khóa bài để các lượt thả cảm xúc và việc xóa bài diễn ra lần lượt, số đếm luôn chính xác. */
  private Post lockReadable(UUID postId, Audience audience) {
    Post post =
        posts.lockById(postId).orElseThrow(() -> new AppException(ErrorCode.ROUTE_NOT_FOUND));
    PostAccess.require(post, audience);
    return post;
  }

  private Optional<PostReaction> findReaction(Audience audience, UUID postId) {
    return reactions.findById(PostReaction.key(audience.viewerId(), postId));
  }

  private PostReactionSummary summarize(Post post, String myReaction) {
    var counts = new HashMap<String, Long>();
    for (var count : reactions.counts(post.getId(), post.getOwnerId())) {
      counts.put(count.getEmoji(), count.getTotal());
    }
    return new PostReactionSummary(Map.copyOf(counts), myReaction);
  }
}
