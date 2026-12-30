package com.loccoc.post_service.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.util.UUID;
import lombok.Getter;

/**
 * Thông tin về một tài khoản mà post-service cần giữ: đã bị xóa chưa và đã đăng bao nhiêu bài trong
 * giờ hiện tại.
 *
 * <p>Dòng này còn được dùng làm khóa: mọi thao tác ghi của cùng một người phải lần lượt đi qua nó.
 */
@Entity
@Table(name = "post_accounts")
@Getter
public class PostAccount {

  @Id private UUID id;

  @Column(nullable = false)
  private boolean deleted;

  /** Phiên bản mới nhất của sự kiện xóa đã nhận từ Kafka. */
  @Column(nullable = false)
  private long eventVersion;

  /** Giờ đang được đếm, tính bằng số giờ kể từ 1/1/1970. */
  private long uploadHour;

  private int uploadCount;

  protected PostAccount() {}

  public PostAccount(UUID id) {
    this.id = id;
  }

  public void delete(long version) {
    deleted = true;
    eventVersion = Math.max(version, eventVersion);
  }

  /** Trừ một lượt đăng; trả về false nếu đã hết lượt trong giờ này. */
  public boolean consumeUpload(long hour, int max) {
    if (hour != uploadHour) {
      uploadHour = hour;
      uploadCount = 0;
    }
    if (uploadCount >= max) {
      return false;
    }
    uploadCount++;
    return true;
  }
}
