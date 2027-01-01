package com.loccoc.post_service.repository;

import com.loccoc.post_service.entity.MediaJob;
import jakarta.persistence.LockModeType;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface MediaJobRepository extends JpaRepository<MediaJob, UUID> {

  Optional<MediaJob> findByPostIdAndOperation(UUID postId, String operation);

  /**
   * Các việc có thể làm ngay: chưa xong, đã tới giờ và không có worker nào đang giữ. Việc mô tả ảnh
   * luôn xếp cuối vì chậm nhất và ít gấp nhất.
   */
  @Query(
      """
      select j.id from MediaJob j
      where j.done = false
        and j.availableAt <= CURRENT_TIMESTAMP
        and (j.leaseUntil is null or j.leaseUntil < CURRENT_TIMESTAMP)
      order by case when j.operation = 'describe_image_v1' then 1 else 0 end, j.availableAt
      limit 10
      """)
  List<UUID> candidates();

  /** Đọc và khóa dòng tới hết transaction (SELECT ... FOR UPDATE). */
  @Lock(LockModeType.PESSIMISTIC_WRITE)
  @Query("select j from MediaJob j where j.id = :id")
  Optional<MediaJob> lockById(@Param("id") UUID id);
}
