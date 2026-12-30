package com.loccoc.post_service.repository;

import com.loccoc.post_service.entity.PostReaction;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface PostReactionRepository extends JpaRepository<PostReaction, String> {

  /** Một dòng kết quả của {@link #counts}. */
  interface EmojiCount {
    String getEmoji();

    long getTotal();
  }

  /** Đếm số lượt theo từng emoji, không tính của chính chủ bài. */
  @Query(
      """
      select r.emoji as emoji, count(r) as total
      from PostReaction r
      where r.postId = :postId and r.viewerId <> :ownerId
      group by r.emoji
      """)
  List<EmojiCount> counts(@Param("postId") UUID postId, @Param("ownerId") UUID ownerId);
}
