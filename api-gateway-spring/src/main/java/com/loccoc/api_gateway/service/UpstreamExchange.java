package com.loccoc.api_gateway.service;

import com.loccoc.api_gateway.exception.AppException;
import com.loccoc.api_gateway.exception.ErrorCode;
import java.io.IOException;
import java.io.InputStream;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;

/**
 * Một lượt gọi tới service đích, kèm thời hạn cho toàn bộ quá trình.
 *
 * <p>Timeout của {@link HttpClient} chỉ tính tới lúc nhận được header. Nếu service đích trả header
 * nhanh nhưng nhỏ giọt phần body, request sẽ treo mãi. Vì vậy ta hẹn giờ để tự đóng luồng đọc khi
 * hết hạn; lệnh đọc đang chờ sẽ lỗi ngay và được đổi thành UPSTREAM_TIMEOUT.
 */
final class UpstreamExchange implements AutoCloseable {

  private final HttpResponse<InputStream> response;
  private final ScheduledFuture<?> deadline;
  private volatile boolean expired;

  private UpstreamExchange(
      HttpResponse<InputStream> response, ScheduledExecutorService scheduler, long remainingMs) {
    this.response = response;
    this.deadline =
        scheduler.schedule(this::expire, Math.max(0, remainingMs), TimeUnit.MILLISECONDS);
  }

  /** Gửi request và chờ tới khi có header phản hồi. Body chưa được đọc ở bước này. */
  static UpstreamExchange open(
      HttpClient client,
      ScheduledExecutorService scheduler,
      HttpRequest.Builder request,
      long timeoutMs)
      throws IOException, InterruptedException {
    long startedAt = System.nanoTime();
    HttpResponse<InputStream> response =
        client.send(
            request.timeout(Duration.ofMillis(timeoutMs)).build(),
            HttpResponse.BodyHandlers.ofInputStream());
    long elapsedMs = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - startedAt);
    return new UpstreamExchange(response, scheduler, timeoutMs - elapsedMs);
  }

  HttpResponse<InputStream> response() {
    return response;
  }

  int status() {
    return response.statusCode();
  }

  boolean expired() {
    return expired;
  }

  /** Đọc trọn body vào bộ nhớ, báo lỗi nếu lớn hơn {@code maxBytes}. */
  byte[] readBody(int maxBytes) throws IOException {
    // Đọc dư một byte để phân biệt "vừa đủ giới hạn" với "vượt giới hạn".
    byte[] body = readUpTo(maxBytes + 1);
    if (body.length > maxBytes) {
      throw new AppException(ErrorCode.UPSTREAM_RESPONSE_TOO_LARGE);
    }
    requireNotExpired();
    return body;
  }

  /** Đọc bỏ một phần body lỗi vì nội dung đó không được trả về client. */
  void discardBody(int maxBytes) throws IOException {
    readUpTo(maxBytes);
    requireNotExpired();
  }

  private byte[] readUpTo(int maxBytes) throws IOException {
    try {
      return response.body().readNBytes(maxBytes);
    } catch (IOException e) {
      requireNotExpired();
      throw e;
    }
  }

  private void requireNotExpired() {
    if (expired) {
      throw new AppException(ErrorCode.UPSTREAM_TIMEOUT);
    }
  }

  private void expire() {
    expired = true;
    try {
      response.body().close();
    } catch (IOException ignored) {
      // Luồng đã đóng hoặc hỏng sẵn: không cần làm gì thêm.
    }
  }

  @Override
  public void close() throws IOException {
    try {
      response.body().close();
    } finally {
      deadline.cancel(false);
    }
  }
}
