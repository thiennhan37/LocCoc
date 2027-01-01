package com.loccoc.post_service.repository;

import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.entity.PostComment;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface PostCommentRepository extends JpaRepository<PostComment, UUID> {
  String READABLE = """
      and ((c.moderationStatus = 'APPROVED' and c.displayLevel in :levels)
        or (c.authorId = :viewer and c.moderationStatus in ('PENDING_REVIEW', 'REJECTED', 'UNKNOWN')))
      """;

  Optional<PostComment> findByPostIdAndId(UUID postId, UUID id);

  Optional<PostComment> findByPostIdAndAuthorIdAndRequestId(UUID postId, UUID authorId, UUID requestId);

  @Query("""
      select c from PostComment c, Post p where p.id = c.postId and p.deletedAt is null
      and p.state = 'active' and p.visibility = 'FRIENDS' and c.moderationStatus = 'PENDING_REVIEW'
      and c.hiddenAt is null and c.deletedAt is null and (c.parentId is null or exists (
        select parent.id from PostComment parent where parent.id = c.parentId and parent.hiddenAt is null
        and parent.deletedAt is null and parent.moderationStatus = 'APPROVED'))
      order by c.createdAt, c.id
      """)
  List<PostComment> reviewQueue(Pageable page);

  @Query("""
      select c from PostComment c where c.postId = :postId and
      c.parentId is not distinct from :parentId
      and c.hiddenAt is null and c.deletedAt is null
      """ + READABLE)
  List<PostComment> firstPage(
      UUID postId, UUID parentId, UUID viewer, Set<CommentDisplayLevel> levels, Pageable page);

  @Query("""
      select c from PostComment c
      where c.postId = :postId and c.parentId is null
        and c.hiddenAt is null and c.deletedAt is null
        """ + READABLE + """
        and (c.createdAt < :createdAt or (c.createdAt = :createdAt and c.id < :id))
      order by c.createdAt desc, c.id desc
      """)
  List<PostComment> olderRoots(UUID postId, Instant createdAt, UUID id, UUID viewer, Set<CommentDisplayLevel> levels, Pageable page);

  @Query("""
      select c from PostComment c
      where c.postId = :postId and c.parentId = :parentId
        and c.hiddenAt is null and c.deletedAt is null
        """ + READABLE + """
        and (c.createdAt > :createdAt or (c.createdAt = :createdAt and c.id > :id))
      order by c.createdAt, c.id
      """)
  List<PostComment> newerReplies(UUID postId, UUID parentId, Instant createdAt, UUID id, UUID viewer, Set<CommentDisplayLevel> levels, Pageable page);

  interface ReplyCount {
    UUID getParentId();
    long getTotal();
  }

  @Query("""
      select c.parentId as parentId, count(c) as total from PostComment c
      where c.postId = :postId and c.parentId in :parentIds
        and c.hiddenAt is null and c.deletedAt is null
        and c.moderationStatus = 'APPROVED' and c.displayLevel in :levels
      group by c.parentId
      """)
  List<ReplyCount> countReplies(UUID postId, List<UUID> parentIds, Set<CommentDisplayLevel> levels);

  interface CommentCount {
    UUID getPostId();
    long getTotal();
  }

  @Query("""
      select c.postId as postId, count(c) as total from PostComment c
      where c.postId in :postIds and c.hiddenAt is null and c.deletedAt is null
        and c.moderationStatus = 'APPROVED' and c.displayLevel in :levels
        and (c.parentId is null or exists (
          select root.id from PostComment root
          where root.id = c.parentId and root.postId = c.postId and root.parentId is null
            and root.hiddenAt is null and root.deletedAt is null
            and root.moderationStatus = 'APPROVED' and root.displayLevel in :levels))
      group by c.postId
      """)
  List<CommentCount> countVisibleByPostIds(List<UUID> postIds, Set<CommentDisplayLevel> levels);

  @Modifying
  @Query("""
      update PostComment c
      set c.deletedAt = coalesce(c.deletedAt, :now), c.body = null, c.prediction = null, c.authorName = ''
      where c.authorId = :authorId
      """)
  void eraseAuthorContent(UUID authorId, Instant now);
}
