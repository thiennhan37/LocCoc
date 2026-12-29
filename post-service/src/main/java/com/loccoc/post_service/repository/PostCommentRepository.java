package com.loccoc.post_service.repository;

import com.loccoc.post_service.entity.PostComment;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface PostCommentRepository extends JpaRepository<PostComment, UUID> {
  Optional<PostComment> findByPostIdAndId(UUID postId, UUID id);

  Optional<PostComment> findByPostIdAndAuthorIdAndRequestId(UUID postId, UUID authorId, UUID requestId);

  List<PostComment> findByPostIdAndParentIdAndHiddenAtIsNullAndDeletedAtIsNull(
      UUID postId, UUID parentId, Pageable page);

  @Query("""
      select c from PostComment c
      where c.postId = :postId and c.parentId is null
        and c.hiddenAt is null and c.deletedAt is null
        and (c.createdAt < :createdAt or (c.createdAt = :createdAt and c.id < :id))
      order by c.createdAt desc, c.id desc
      """)
  List<PostComment> olderRoots(UUID postId, Instant createdAt, UUID id, Pageable page);

  @Query("""
      select c from PostComment c
      where c.postId = :postId and c.parentId = :parentId
        and c.hiddenAt is null and c.deletedAt is null
        and (c.createdAt > :createdAt or (c.createdAt = :createdAt and c.id > :id))
      order by c.createdAt, c.id
      """)
  List<PostComment> newerReplies(UUID postId, UUID parentId, Instant createdAt, UUID id, Pageable page);

  interface ReplyCount {
    UUID getParentId();
    long getTotal();
  }

  @Query("""
      select c.parentId as parentId, count(c) as total from PostComment c
      where c.postId = :postId and c.parentId in :parentIds
        and c.hiddenAt is null and c.deletedAt is null
      group by c.parentId
      """)
  List<ReplyCount> countReplies(UUID postId, List<UUID> parentIds);

  @Modifying
  @Query("""
      update PostComment c
      set c.deletedAt = coalesce(c.deletedAt, :now), c.body = null, c.authorName = ''
      where c.authorId = :authorId
      """)
  void eraseAuthorContent(UUID authorId, Instant now);
}
