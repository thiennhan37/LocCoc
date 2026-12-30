package com.loccoc.post_service.repository;

import com.loccoc.post_service.entity.PostAccount;
import jakarta.persistence.LockModeType;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface PostAccountRepository extends JpaRepository<PostAccount, UUID> {

  /** Đọc và khóa dòng tới hết transaction (SELECT ... FOR UPDATE). */
  @Lock(LockModeType.PESSIMISTIC_WRITE)
  @Query("select a from PostAccount a where a.id = :id")
  Optional<PostAccount> lockById(@Param("id") UUID id);
}
