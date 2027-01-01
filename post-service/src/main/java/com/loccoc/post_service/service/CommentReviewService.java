package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.entity.PostComment;
import com.loccoc.post_service.exception.*;
import com.loccoc.post_service.repository.*;
import java.util.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.domain.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class CommentReviewService {
  public record Item(UUID id, UUID postId, String body, int version, String prediction, boolean authorRequested) {
    static Item from(PostComment c) {
      return new Item(c.getId(), c.getPostId(), c.getBody(), c.getContentVersion(), c.getPrediction(), false);
    }
  }
  public record Decision(int version, String status, CommentDisplayLevel displayLevel) {}
  private final PostCommentRepository comments;
  private final PostRepository posts;
  private final CommentReviewRequestRepository requests;
  private final boolean manualReview;
  private final JdbcTemplate db;
  public CommentReviewService(PostCommentRepository comments, PostRepository posts,
      CommentReviewRequestRepository requests, JdbcTemplate db,
      @Value("${post.comment-manual-review-enabled:false}") boolean manualReview) {
    this.comments = comments;
    this.posts = posts;
    this.requests = requests;
    this.db = db;
    this.manualReview = manualReview;
  }
  public List<Item> queue() {
    var items = new ArrayList<Item>();
    for (var request : requests.queue(PageRequest.ofSize(50))) {
      items.add(new Item(request.getCommentId(), request.getPostId(), request.getBody(),
          request.getContentVersion(), request.getPrediction(), true));
    }
    if (manualReview && items.size() < 50) {
      comments.reviewQueue(PageRequest.ofSize(50 - items.size())).stream().map(Item::from).forEach(items::add);
    }
    return items;
  }
  @Transactional
  public void decide(UUID actor, UUID postId, UUID id, Decision decision) {
    if (decision.version() < 1) throw new AppException(ErrorCode.INVALID_PARAMETER);
    var post = posts.lockById(postId).orElseThrow(() -> new AppException(ErrorCode.ROUTE_NOT_FOUND));
    var c = comments.findByPostIdAndId(postId, id).orElseThrow(() -> new AppException(ErrorCode.ROUTE_NOT_FOUND));
    if (post.getDeletedAt() != null || !"active".equals(post.getState()) || !"FRIENDS".equals(post.getVisibility())
        || !c.visible()) {
      throw new AppException(ErrorCode.CONFLICT);
    }
    boolean requested = requests.existsByCommentIdAndContentVersion(id, decision.version());
    boolean approved = "APPROVED".equals(decision.status()) && decision.displayLevel() != null
        && (!requested || decision.displayLevel() != CommentDisplayLevel.HATE);
    boolean rejected = "REJECTED".equals(decision.status()) && (decision.displayLevel() == null
        || (requested && decision.displayLevel() == CommentDisplayLevel.HATE));
    if (!approved && !rejected) throw new AppException(ErrorCode.INVALID_PARAMETER);
    if (requested) {
      var count = db.queryForObject(
          "select count(*) from comment_reviews where comment_id=? and content_version=?",
          Integer.class, id, decision.version());
      if (count != null && count > 0) throw new AppException(ErrorCode.CONFLICT);
      if (c.getContentVersion() == decision.version()) c.resolveRequestedReview(decision.displayLevel());
    } else {
      if (!manualReview || !"PENDING_REVIEW".equals(c.getModerationStatus())
          || c.getContentVersion() != decision.version()) throw new AppException(ErrorCode.CONFLICT);
      if (c.getParentId() != null && comments.findById(c.getParentId())
          .filter(p -> p.visible() && "APPROVED".equals(p.getModerationStatus())).isEmpty()) {
        throw new AppException(ErrorCode.CONFLICT);
      }
      c.review(decision.displayLevel());
    }
    db.update("insert into comment_reviews(id,comment_id,content_version,reviewer_id,decision,display_level,reviewed_at) values(?,?,?,?,?,?,current_timestamp)",
        UUID.randomUUID(), id, decision.version(), actor, decision.status(), decision.displayLevel() == null ? null : decision.displayLevel().name());
  }
}
