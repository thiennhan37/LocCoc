package com.loccoc.post_service.service;

import java.io.IOException;
import java.net.http.HttpResponse;
import java.nio.ByteBuffer;
import java.util.List;
import java.util.concurrent.CompletionStage;
import java.util.concurrent.Flow;

/**
 * Đọc body của phản hồi HTTP thành {@code byte[]}, nhưng ngắt kết nối ngay khi vượt quá giới hạn.
 *
 * <p>Handler có sẵn {@code ofByteArray()} đọc hết mọi thứ được gửi tới, nên một phản hồi khổng lồ có
 * thể làm cạn bộ nhớ.
 */
final class BoundedBodyHandler implements HttpResponse.BodyHandler<byte[]> {

  private final int maxBytes;

  BoundedBodyHandler(int maxBytes) {
    this.maxBytes = maxBytes;
  }

  @Override
  public HttpResponse.BodySubscriber<byte[]> apply(HttpResponse.ResponseInfo info) {
    return new BoundedSubscriber(maxBytes);
  }

  /** Chuyển dữ liệu cho bộ đọc có sẵn, chỉ thêm việc đếm số byte. */
  private static final class BoundedSubscriber implements HttpResponse.BodySubscriber<byte[]> {

    private final HttpResponse.BodySubscriber<byte[]> delegate =
        HttpResponse.BodySubscribers.ofByteArray();
    private final int maxBytes;
    private Flow.Subscription subscription;
    private long received;
    /** Đã kết thúc (xong hoặc lỗi); mọi tín hiệu đến sau đều bị bỏ qua. */
    private boolean ended;

    BoundedSubscriber(int maxBytes) {
      this.maxBytes = maxBytes;
    }

    @Override
    public CompletionStage<byte[]> getBody() {
      return delegate.getBody();
    }

    @Override
    public void onSubscribe(Flow.Subscription subscription) {
      this.subscription = subscription;
      delegate.onSubscribe(subscription);
    }

    @Override
    public void onNext(List<ByteBuffer> chunks) {
      if (ended) {
        return;
      }
      for (ByteBuffer chunk : chunks) {
        received += chunk.remaining();
      }
      if (received > maxBytes) {
        ended = true;
        subscription.cancel();
        delegate.onError(new IOException("AI response too large"));
        return;
      }
      delegate.onNext(chunks);
    }

    @Override
    public void onError(Throwable error) {
      if (!ended) {
        ended = true;
        delegate.onError(error);
      }
    }

    @Override
    public void onComplete() {
      if (!ended) {
        ended = true;
        delegate.onComplete();
      }
    }
  }
}
