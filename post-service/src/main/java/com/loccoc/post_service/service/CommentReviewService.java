package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.entity.PostComment;
import com.loccoc.post_service.exception.*;
import com.loccoc.post_service.repository.*;
import java.util.*;
import org.springframework.data.domain.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class CommentReviewService {
  public record Item(UUID id, UUID postId, String body, int version, String prediction) {
    static Item from(PostComment c) {
      return new Item(c.getId(), c.getPostId(), c.getBody(), c.getContentVersion(), c.getPrediction());
    }
  }
  public record Decision(int version, String status, CommentDisplayLevel displayLevel) {}
  private final PostCommentRepository comments;
  private final PostRepository posts;
  private final JdbcTemplate db;
  public CommentReviewService(PostCommentRepository comments, PostRepository posts, JdbcTemplate db) {
    this.comments = comments;
    this.posts = posts;
    this.db = db;
  }
  public List<Item> queue() {
    return comments.reviewQueue(PageRequest.ofSize(50)).stream().map(Item::from).toList();
  }
  @Transactional
  public void decide(UUID actor, UUID postId, UUID id, Decision decision) {
    if (!("APPROVED".equals(decision.status()) && decision.displayLevel() != null)
        && !("REJECTED".equals(decision.status()) && decision.displayLevel() == null))
      throw new AppException(ErrorCode.INVALID_PARAMETER);
    var post = posts.lockById(postId).orElseThrow(() -> new AppException(ErrorCode.ROUTE_NOT_FOUND));
    var c = comments.findByPostIdAndId(postId, id).orElseThrow(() -> new AppException(ErrorCode.ROUTE_NOT_FOUND));
    if (post.getDeletedAt() != null || !"active".equals(post.getState()) || !"FRIENDS".equals(post.getVisibility())
        || !c.visible() || !"PENDING_REVIEW".equals(c.getModerationStatus()) || c.getContentVersion() != decision.version())
      throw new AppException(ErrorCode.CONFLICT);
    if (c.getParentId() != null && comments.findById(c.getParentId())
        .filter(p -> p.visible() && "APPROVED".equals(p.getModerationStatus())).isEmpty())
      throw new AppException(ErrorCode.CONFLICT);
    c.review(decision.displayLevel());
    db.update("insert into comment_reviews(id,comment_id,content_version,reviewer_id,decision,display_level,reviewed_at) values(?,?,?,?,?,?,current_timestamp)",
        UUID.randomUUID(), id, decision.version(), actor, decision.status(), decision.displayLevel() == null ? null : decision.displayLevel().name());
  }
}
