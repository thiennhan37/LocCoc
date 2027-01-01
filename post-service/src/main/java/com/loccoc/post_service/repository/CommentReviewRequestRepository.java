package com.loccoc.post_service.repository;

import com.loccoc.post_service.entity.CommentReviewRequest;
import java.util.List;
import java.util.UUID;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface CommentReviewRequestRepository extends JpaRepository<CommentReviewRequest, UUID> {
  interface QueueItem {
    UUID getCommentId();
    UUID getPostId();
    int getContentVersion();
    String getBody();
    String getPrediction();
  }

  @Query("""
      select r.commentId as commentId, c.postId as postId, r.contentVersion as contentVersion,
             r.body as body, r.prediction as prediction
      from CommentReviewRequest r, PostComment c, Post p
      where r.commentId = c.id and c.postId = p.id and c.deletedAt is null and c.hiddenAt is null
        and p.deletedAt is null and p.state = 'active' and p.visibility = 'FRIENDS'
        and not exists (select d.id from CommentReview d
                        where d.commentId = r.commentId and d.version = r.contentVersion)
      order by r.requestedAt, r.id
      """)
  List<QueueItem> queue(Pageable page);

  boolean existsByCommentIdAndContentVersion(UUID commentId, int contentVersion);

  @Modifying
  @Query("delete from CommentReviewRequest r where r.commentId = :commentId")
  void eraseComment(UUID commentId);

  @Modifying
  @Query("""
      delete from CommentReviewRequest r where r.commentId in (
        select c.id from PostComment c where c.authorId = :authorId)
      """)
  void eraseAuthor(UUID authorId);
}
