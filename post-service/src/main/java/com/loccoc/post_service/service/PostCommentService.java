package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.PostCommentResponse;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.entity.PostComment;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.PostCommentRepository;
import com.loccoc.post_service.repository.PostRepository;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class PostCommentService {
  private static final Sort CHRONOLOGICAL = Sort.by("createdAt", "id");
  private final PostRepository posts;
  private final PostCommentRepository comments;
  private final FeedAudienceClient audience;
  private final PostAccounts accounts;
  private final TransactionTemplate transactions;

  public PostCommentService(PostRepository posts, PostCommentRepository comments,
      FeedAudienceClient audience, PostAccounts accounts, PlatformTransactionManager manager) {
    this.posts = posts;
    this.comments = comments;
    this.audience = audience;
    this.accounts = accounts;
    this.transactions = new TransactionTemplate(manager);
  }

  public PostCommentResponse.Page list(String token, UUID postId, UUID parentId, UUID cursor, int limit) {
    var viewer = audience.resolve(token);
    if (limit < 1 || limit > 50) throw new AppException(ErrorCode.INVALID_PARAMETER);
    var post = requireSocialPost(posts.findById(postId).orElseThrow(PostCommentService::notFound), viewer);
    if (parentId != null) requireRoot(postId, parentId);

    var page = PageRequest.ofSize(limit + 1);
    List<PostComment> rows;
    if (cursor == null) {
      var sort = parentId == null ? Sort.by(Sort.Direction.DESC, "createdAt", "id") : CHRONOLOGICAL;
      rows = comments.findByPostIdAndParentIdAndHiddenAtIsNullAndDeletedAtIsNull(
          postId, parentId, page.withSort(sort));
    } else {
      var anchor = requireComment(postId, cursor);
      if (!Objects.equals(anchor.getParentId(), parentId)) throw new AppException(ErrorCode.INVALID_PARAMETER);
      rows = parentId == null
          ? comments.olderRoots(postId, anchor.getCreatedAt(), anchor.getId(), page)
          : comments.newerReplies(postId, parentId, anchor.getCreatedAt(), anchor.getId(), page);
    }

    boolean hasMore = rows.size() > limit;
    var visible = hasMore ? rows.subList(0, limit) : rows;
    var counts = new HashMap<UUID, Long>();
    if (parentId == null && !visible.isEmpty()) {
      var roots = visible.stream().map(PostComment::getId).toList();
      comments.countReplies(postId, roots).forEach(count -> counts.put(count.getParentId(), count.getTotal()));
    }
    return new PostCommentResponse.Page(
        visible.stream().map(comment -> response(comment, post, viewer.viewerId(), counts)).toList(),
        hasMore ? visible.getLast().getId() : null);
  }

  public PostCommentResponse create(String token, UUID postId, PostCommentResponse.Create request) {
    var viewer = audience.resolve(token);
    String body = validateBody(request.body());
    if (request.requestId() == null) throw new AppException(ErrorCode.INVALID_PARAMETER);
    accounts.ensure(viewer.viewerId());
    return transactions.execute(status -> {
      accounts.lock(viewer.viewerId());
      var post = lockSocialPost(postId, viewer);
      if (request.parentId() != null) requireRoot(postId, request.parentId());
      var existing = comments.findByPostIdAndAuthorIdAndRequestId(postId, viewer.viewerId(), request.requestId());
      if (existing.isPresent()) {
        var comment = existing.get();
        if (!Objects.equals(comment.getParentId(), request.parentId())) throw new AppException(ErrorCode.CONFLICT);
        if (!comment.visible()) throw notFound();
        return responseWithCount(comment, post, viewer.viewerId());
      }
      var author = viewer.authors().get(viewer.viewerId());
      String name = author.displayName();
      if (name == null || name.isBlank()) name = author.username();
      var comment = comments.save(new PostComment(postId, request.parentId(), viewer.viewerId(),
          request.requestId(), name, body));
      return response(comment, post, viewer.viewerId(), Map.of());
    });
  }

  public PostCommentResponse edit(String token, UUID postId, UUID commentId, String text) {
    var viewer = audience.resolve(token);
    String body = validateBody(text);
    accounts.ensure(viewer.viewerId());
    return transactions.execute(status -> {
      accounts.lock(viewer.viewerId());
      var post = lockSocialPost(postId, viewer);
      var comment = requireComment(postId, commentId);
      if (!comment.visible()) throw notFound();
      if (!comment.getAuthorId().equals(viewer.viewerId())) throw new AppException(ErrorCode.ACCESS_DENIED);
      if (comment.getParentId() != null) requireRoot(postId, comment.getParentId());
      comment.edit(body);
      return responseWithCount(comment, post, viewer.viewerId());
    });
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

  private void requireRoot(UUID postId, UUID parentId) {
    var parent = requireComment(postId, parentId);
    if (!parent.visible()) throw notFound();
    if (parent.getParentId() != null) throw new AppException(ErrorCode.INVALID_PARAMETER);
  }

  private PostCommentResponse responseWithCount(PostComment comment, Post post, UUID viewerId) {
    long count = comment.getParentId() == null
        ? comments.countReplies(post.getId(), List.of(comment.getId())).stream()
            .mapToLong(PostCommentRepository.ReplyCount::getTotal).sum()
        : 0;
    return response(comment, post, viewerId, Map.of(comment.getId(), count));
  }

  private static PostCommentResponse response(PostComment comment, Post post, UUID viewerId,
      Map<UUID, Long> counts) {
    boolean author = viewerId.equals(comment.getAuthorId());
    return new PostCommentResponse(comment.getId(), comment.getParentId(), comment.getAuthorName(),
        comment.getBody(), comment.getCreatedAt(), comment.getEditedAt(),
        counts.getOrDefault(comment.getId(), 0L), author, !author && viewerId.equals(post.getOwnerId()));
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
