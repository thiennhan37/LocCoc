package com.loccoc.post_service.repository;

import com.loccoc.post_service.entity.Post;
import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface PostRepository extends JpaRepository<Post, UUID> {

  /** Đọc và khóa dòng tới hết transaction (SELECT ... FOR UPDATE). */
  @Lock(LockModeType.PESSIMISTIC_WRITE)
  @Query("select p from Post p where p.id = :id")
  Optional<Post> lockById(@Param("id") UUID id);

  /** Các bản nháp bị bỏ quên: tạo trước {@code cutoff} mà vẫn chưa có file. */
  @Query(
      """
      select p.id from Post p
      where p.state = 'draft' and p.deletedAt is null and p.createdAt < :cutoff
      order by p.createdAt
      limit 100
      """)
  List<UUID> expiredDrafts(@Param("cutoff") Instant cutoff);

  List<Post> findByOwnerIdAndDeletedAtIsNull(UUID ownerId);

  long countByOwnerIdAndDeletedAtIsNull(UUID ownerId);
}
