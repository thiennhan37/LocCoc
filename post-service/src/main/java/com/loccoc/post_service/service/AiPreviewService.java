package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.AiPreviewRequest;
import com.loccoc.post_service.entity.AiPreviewAttempt;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.AiPreviewAttemptRepository;
import jakarta.persistence.EntityManager;
import java.time.Instant;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Xem trước ảnh chỉnh bằng AI.
 *
 * <p>Mỗi lần gọi AI đều tốn tiền, nên lượt gọi được ghi vào database <b>trước</b> khi gọi. Dù kết
 * quả ra sao, mã yêu cầu đó không dùng lại được nữa.
 */
@Service
public class AiPreviewService {

  private static final int MAX_ATTEMPTS = 5;
  private static final int WINDOW_SECONDS = 60;

  private final UserIdentityClient identity;
  private final PhotoDecoder decoder;
  private final AiImageClient ai;
  private final AiPreviewAttemptRepository attempts;
  private final EntityManager entities;
  private final TransactionTemplate transactions;

  public AiPreviewService(
      UserIdentityClient identity,
      PhotoDecoder decoder,
      AiImageClient ai,
      AiPreviewAttemptRepository attempts,
      EntityManager entities,
      PlatformTransactionManager manager) {
    this.identity = identity;
    this.decoder = decoder;
    this.ai = ai;
    this.attempts = attempts;
    this.entities = entities;
    this.transactions = new TransactionTemplate(manager);
  }

  public AiImageClient.Result enhance(AiPreviewRequest request, String token) {
    UUID owner = identity.resolve(token);
    var image = decoder.decode(request.imageBase64());
    ai.ensureConfigured();
    claimAttempt(request.requestId(), owner);
    // Gọi mạng nằm ngoài cả lock lẫn transaction, vì có thể kéo dài tới hơn một phút.
    return ai.enhance(image.bytes(), request.filterId(), request.requestId());
  }

  /**
   * Ghi nhận một lượt gọi. {@code synchronized} giúp việc đếm lượt chính xác trong một instance; khi
   * chạy nhiều instance, khóa chính của bảng vẫn bảo đảm một mã không được dùng hai lần.
   */
  private synchronized void claimAttempt(UUID requestId, UUID owner) {
    if (attempts.existsById(requestId)) {
      throw new AppException(ErrorCode.CONFLICT);
    }
    Instant windowStart = Instant.now().minusSeconds(WINDOW_SECONDS);
    if (attempts.countByOwnerIdAndCreatedAtAfter(owner, windowStart) >= MAX_ATTEMPTS) {
      throw new AppException(ErrorCode.TOO_MANY_REQUESTS);
    }
    try {
      transactions.executeWithoutResult(
          status -> {
            // Dùng persist thay cho save(): save() sẽ ghi đè nếu id đã tồn tại, còn persist báo lỗi.
            entities.persist(new AiPreviewAttempt(requestId, owner));
            entities.flush();
          });
    } catch (RuntimeException e) {
      // Nếu mã đã xuất hiện thì có instance khác vừa ghi trước; còn lại là lỗi database.
      boolean claimedElsewhere = attempts.existsById(requestId);
      throw new AppException(
          claimedElsewhere ? ErrorCode.CONFLICT : ErrorCode.SERVICE_UNAVAILABLE);
    }
  }
}
