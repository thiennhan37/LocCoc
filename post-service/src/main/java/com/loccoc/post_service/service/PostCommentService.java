package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.PostCommentResponse;
import com.loccoc.post_service.dto.PostCommentResponse.View;
import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.entity.CommentReviewRequest;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.entity.PostComment;
import com.loccoc.post_service.entity.PostComment.ModerationAction;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.PostCommentRepository;
import com.loccoc.post_service.repository.CommentReviewRequestRepository;
import com.loccoc.post_service.repository.PostRepository;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class PostCommentService {
  private static final Sort CHRONOLOGICAL = Sort.by("createdAt", "id");
  private final PostRepository posts;
  private final PostCommentRepository comments;
  private final CommentReviewRequestRepository requests;
  private final FeedAudienceClient audience;
  private final PostAccounts accounts;
  private final MomentAiClient ai;
  private final boolean manualReview;
  private final TransactionTemplate transactions;

  public PostCommentService(PostRepository posts, PostCommentRepository comments,
      CommentReviewRequestRepository requests, FeedAudienceClient audience, PostAccounts accounts,
      PlatformTransactionManager manager, MomentAiClient ai,
      @Value("${post.comment-manual-review-enabled:false}") boolean manualReview) {
    this.manualReview = manualReview;
    this.ai = ai;
    this.posts = posts;
    this.comments = comments;
    this.requests = requests;
    this.audience = audience;
    this.accounts = accounts;
    this.transactions = new TransactionTemplate(manager);
  }

  @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
  public PostCommentResponse.Page list(String token, UUID postId, UUID parentId, UUID cursor, int limit, View view) {
    var viewer = audience.resolve(token);
    if (limit < 1 || limit > 50) throw new AppException(ErrorCode.INVALID_PARAMETER);
    var post = requireSocialPost(posts.findById(postId).orElseThrow(PostCommentService::notFound), viewer);
    boolean owner = post.getOwnerId().equals(viewer.viewerId());
    var levels = displayLevels(view, owner);
    if (parentId != null) requireRoot(postId, parentId, levels);

    var page = PageRequest.ofSize(limit + 1);
    List<PostComment> rows;
    if (cursor == null) {
      var sort = parentId == null ? Sort.by(Sort.Direction.DESC, "createdAt", "id") : CHRONOLOGICAL;
      rows = comments.firstPage(
          postId, parentId, viewer.viewerId(), levels, page.withSort(sort));
    } else {
      var anchor = requireComment(postId, cursor);
      if (!Objects.equals(anchor.getParentId(), parentId)) throw new AppException(ErrorCode.INVALID_PARAMETER);
      if (approved(anchor) ? !levels.contains(anchor.getDisplayLevel()) : !anchor.getAuthorId().equals(viewer.viewerId()))
        throw notFound();
      rows = parentId == null
          ? comments.olderRoots(postId, anchor.getCreatedAt(), anchor.getId(), viewer.viewerId(), levels, page)
          : comments.newerReplies(postId, parentId, anchor.getCreatedAt(), anchor.getId(), viewer.viewerId(), levels, page);
    }

    boolean hasMore = rows.size() > limit;
    var visible = hasMore ? rows.subList(0, limit) : rows;
    var counts = new HashMap<UUID, Long>();
    if (parentId == null && !visible.isEmpty()) {
      var roots = visible.stream().filter(PostCommentService::approved).map(PostComment::getId).toList();
      if (!roots.isEmpty()) comments.countReplies(postId, roots, levels)
          .forEach(count -> counts.put(count.getParentId(), count.getTotal()));
    }
    long commentCount = comments.countVisibleByPostIds(List.of(postId), CommentDisplayLevel.EXPANDED_LEVELS)
        .stream().findFirst().map(PostCommentRepository.CommentCount::getTotal).orElse(0L);
    return new PostCommentResponse.Page(
        visible.stream().map(comment -> response(comment, post, viewer.viewerId(), counts)).toList(),
        hasMore ? visible.getLast().getId() : null, owner, commentCount);
  }

  private record WriteResult(PostCommentResponse response, boolean needsPrediction) {}

  public PostCommentResponse create(String token, UUID postId, PostCommentResponse.Create request, View view) {
    var viewer = audience.resolve(token);
    String body = validateBody(request.body());
    if (request.requestId() == null) throw new AppException(ErrorCode.INVALID_PARAMETER);
    accounts.ensure(viewer.viewerId());
    var result = transactions.execute(status -> {
      accounts.lock(viewer.viewerId());
      var post = lockSocialPost(postId, viewer);
      var levels = displayLevels(view, post.getOwnerId().equals(viewer.viewerId()));
      if (request.parentId() != null) requireRoot(postId, request.parentId(), levels);
      var existing = comments.findByPostIdAndAuthorIdAndRequestId(postId, viewer.viewerId(), request.requestId());
      if (existing.isPresent()) {
        var comment = existing.get();
        if (!Objects.equals(comment.getParentId(), request.parentId())) throw new AppException(ErrorCode.CONFLICT);
        if (!comment.visible()) throw notFound();
        return new WriteResult(responseWithCount(comment, post, viewer.viewerId(), levels), false);
      }
      var author = viewer.authors().get(viewer.viewerId());
      String name = author.displayName();
      if (name == null || name.isBlank()) name = author.username();
      var comment = comments.save(new PostComment(postId, request.parentId(), viewer.viewerId(),
          request.requestId(), name, body, manualReview));
      return new WriteResult(response(comment, post, viewer.viewerId(), Map.of()), true);
    });
    return result.needsPrediction()
        ? applyPrediction(postId, result.response(), viewer.viewerId(), view) : result.response();
  }

  public PostCommentResponse edit(String token, UUID postId, UUID commentId, String text, View view) {
    var viewer = audience.resolve(token);
    String body = validateBody(text);
    accounts.ensure(viewer.viewerId());
    var result = transactions.execute(status -> {
      accounts.lock(viewer.viewerId());
      var post = lockSocialPost(postId, viewer);
      var comment = requireComment(postId, commentId);
      if (!comment.visible()) throw notFound();
      if (!comment.getAuthorId().equals(viewer.viewerId())) throw new AppException(ErrorCode.ACCESS_DENIED);
      var levels = displayLevels(view, post.getOwnerId().equals(viewer.viewerId()));
      if (comment.getParentId() != null) requireRoot(postId, comment.getParentId(), levels);
      boolean changed = !body.equals(comment.getBody());
      comment.edit(body, manualReview);
      return new WriteResult(responseWithCount(comment, post, viewer.viewerId(), levels), changed);
    });
    return result.needsPrediction()
        ? applyPrediction(postId, result.response(), viewer.viewerId(), view) : result.response();
  }

  private PostCommentResponse applyPrediction(UUID postId, PostCommentResponse result, UUID author, View view) {
    var outcome = ai.predictComment(author, result.body());
    String prediction = outcome instanceof MomentAiClient.CommentPrediction valid ? valid.json() : null;
    return transactions.execute(status -> {
      var post = posts.lockById(postId).orElse(null);
      if (post == null || post.getDeletedAt() != null) return result;
      var current = comments.findByPostIdAndId(postId, result.id()).orElse(null);
      if (current == null || !current.visible() || current.getContentVersion() != result.contentVersion())
        return result;

      if ("PENDING_REVIEW".equals(current.getModerationStatus())) {
        if (prediction != null) current.recordPrediction(prediction);
      } else if ("AI_PENDING".equals(current.getModerationReason())) {
        var decision = CommentModerationPolicy.decide(outcome);
        current.recordAutomaticDecision(decision.level(), decision.reason(), prediction);
      }
      return responseWithCount(current, post, author, displayLevels(view, post.getOwnerId().equals(author)));
    });
  }

  public PostCommentResponse moderate(String token, UUID postId, UUID commentId,
      PostCommentResponse.Moderate request, View view) {
    if (request.contentVersion() < 1 || request.action() == null) {
      throw new AppException(ErrorCode.INVALID_PARAMETER);
    }
    var viewer = audience.resolve(token);
    accounts.ensure(viewer.viewerId());
    var result = transactions.execute(status -> {
      accounts.lock(viewer.viewerId());
      var post = lockSocialPost(postId, viewer);
      var comment = requireComment(postId, commentId);
      if (!comment.visible() || !comment.getAuthorId().equals(viewer.viewerId())) throw notFound();
      if (comment.getContentVersion() != request.contentVersion()) throw new AppException(ErrorCode.CONFLICT);
      var levels = displayLevels(view, post.getOwnerId().equals(viewer.viewerId()));
      if (comment.getParentId() != null) requireRoot(postId, comment.getParentId(), levels);
      boolean needsPrediction = false;
      var action = comment.moderationAction();
      switch (request.action()) {
        case CONFIRM -> {
          if (action == ModerationAction.CONFIRM || action == ModerationAction.UNCERTAIN_CONFIRM
              || action == ModerationAction.PUBLISH) {
            comment.confirmPublication();
          } else if (!approved(comment) || !(comment.acceptsReviewRequest()
              || "REVIEW_APPROVED".equals(comment.getModerationReason()))) {
            throw new AppException(ErrorCode.CONFLICT);
          }
        }
        case REQUEST_REVIEW -> {
          if (!comment.isReviewRequested()) {
            if (!comment.acceptsReviewRequest()) throw new AppException(ErrorCode.CONFLICT);
            requests.save(new CommentReviewRequest(comment));
            comment.requestReview();
          }
        }
        case RETRY -> {
          if (action == ModerationAction.RETRY) {
            comment.retryModeration();
            needsPrediction = true;
          }
        }
      }
      return new WriteResult(responseWithCount(comment, post, viewer.viewerId(), levels), needsPrediction);
    });
    return result.needsPrediction()
        ? applyPrediction(postId, result.response(), viewer.viewerId(), view) : result.response();
  }

  public void delete(String token, UUID postId, UUID commentId) {
    var viewer = audience.resolve(token);
    transactions.executeWithoutResult(status -> {
      lockSocialPost(postId, viewer);
      var comment = requireComment(postId, commentId);
      if (!comment.getAuthorId().equals(viewer.viewerId())) {
        if (!comment.visible()) throw notFound();
        throw new AppException(ErrorCode.ACCESS_DENIED);
      }
      requests.eraseComment(comment.getId());
      comment.delete();
    });
  }

  public void hide(String token, UUID postId, UUID commentId) {
    var viewer = audience.resolve(token);
    transactions.executeWithoutResult(status -> {
      var post = lockSocialPost(postId, viewer);
      if (!post.getOwnerId().equals(viewer.viewerId())) throw new AppException(ErrorCode.ACCESS_DENIED);
      var comment = requireComment(postId, commentId);
      if (comment.getDeletedAt() != null) throw notFound();
      if (comment.getAuthorId().equals(viewer.viewerId())) throw new AppException(ErrorCode.ACCESS_DENIED);
      comment.hide();
    });
  }

  private Post lockSocialPost(UUID postId, FeedAudienceClient.Audience viewer) {
    return requireSocialPost(posts.lockById(postId).orElseThrow(PostCommentService::notFound), viewer);
  }

  private static Post requireSocialPost(Post post, FeedAudienceClient.Audience viewer) {
    if (!"FRIENDS".equals(post.getVisibility())) throw notFound();
    PostAccess.require(post, viewer);
    return post;
  }

  private PostComment requireComment(UUID postId, UUID commentId) {
    return comments.findByPostIdAndId(postId, commentId).orElseThrow(PostCommentService::notFound);
  }

  private static Set<CommentDisplayLevel> displayLevels(View view, boolean owner) {
    return switch (view) {
      case DEFAULT -> Set.of(CommentDisplayLevel.CLEAN);
      case EXPANDED -> CommentDisplayLevel.EXPANDED_LEVELS;
      case ALL -> {
        if (!owner) throw new AppException(ErrorCode.ACCESS_DENIED);
        yield Set.of(CommentDisplayLevel.values());
      }
    };
  }

  private static boolean approved(PostComment comment) {
    return "APPROVED".equals(comment.getModerationStatus()) && comment.getDisplayLevel() != null;
  }

  private void requireRoot(UUID postId, UUID parentId, Set<CommentDisplayLevel> levels) {
    var parent = requireComment(postId, parentId);
    if (!parent.visible() || !approved(parent) || !levels.contains(parent.getDisplayLevel())) throw notFound();
    if (parent.getParentId() != null) throw new AppException(ErrorCode.INVALID_PARAMETER);
  }

  private PostCommentResponse responseWithCount(PostComment comment, Post post, UUID viewerId,
      Set<CommentDisplayLevel> levels) {
    long count = comment.getParentId() == null && approved(comment) && levels.contains(comment.getDisplayLevel())
        ? comments.countReplies(post.getId(), List.of(comment.getId()), levels).stream()
            .mapToLong(PostCommentRepository.ReplyCount::getTotal).sum()
        : 0;
    return response(comment, post, viewerId, Map.of(comment.getId(), count));
  }

  private static PostCommentResponse response(PostComment comment, Post post, UUID viewerId,
      Map<UUID, Long> counts) {
    boolean author = viewerId.equals(comment.getAuthorId());
    return new PostCommentResponse(comment.getId(), comment.getParentId(), comment.getAuthorName(),
        comment.getBody(), comment.getCreatedAt(), comment.getEditedAt(),
        counts.getOrDefault(comment.getId(), 0L), author, !author && viewerId.equals(post.getOwnerId()),
        comment.getModerationStatus(), comment.getContentVersion(), comment.getDisplayLevel(),
        author ? comment.moderationAction() : null, author && comment.acceptsReviewRequest(),
        author && comment.isReviewRequested());
  }

  private static String validateBody(String value) {
    if (value == null || value.length() > 4000) throw new AppException(ErrorCode.INVALID_PARAMETER);
    String body = value.replace("\r\n", "\n").replace('\r', '\n').strip();
    if (body.codePointCount(0, body.length()) > 1000
        || body.codePoints().noneMatch(cp -> !Character.isWhitespace(cp) && !Character.isSpaceChar(cp)
            && Character.getType(cp) != Character.FORMAT)
        || body.codePoints().anyMatch(cp -> (Character.isISOControl(cp) && cp != '\n' && cp != '\t')
            || Character.getType(cp) == Character.SURROGATE)) {
      throw new AppException(ErrorCode.INVALID_PARAMETER);
    }
    return body;
  }

  private static AppException notFound() {
    return new AppException(ErrorCode.ROUTE_NOT_FOUND);
  }
}
