package com.loccoc.post_service.configuration;

import jakarta.servlet.ReadListener;
import jakarta.servlet.ServletInputStream;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletRequestWrapper;
import java.io.BufferedReader;
import java.io.ByteArrayInputStream;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;

/**
 * Request có body đã được đọc sẵn vào bộ nhớ.
 *
 * <p>Body gốc của servlet chỉ đọc được một lần. Filter đã đọc để đo dung lượng, nên phải bọc lại thì
 * controller mới đọc được lần nữa.
 */
class CachedBodyRequest extends HttpServletRequestWrapper {

  private final byte[] body;

  CachedBodyRequest(HttpServletRequest request, byte[] body) {
    super(request);
    this.body = body;
  }

  @Override
  public ServletInputStream getInputStream() {
    return new CachedBodyStream(body);
  }

  @Override
  public BufferedReader getReader() {
    return new BufferedReader(new InputStreamReader(getInputStream(), StandardCharsets.UTF_8));
  }

  private static class CachedBodyStream extends ServletInputStream {

    private final ByteArrayInputStream stream;

    CachedBodyStream(byte[] body) {
      this.stream = new ByteArrayInputStream(body);
    }

    @Override
    public int read() {
      return stream.read();
    }

    @Override
    public int read(byte[] buffer, int offset, int length) {
      return stream.read(buffer, offset, length);
    }

    @Override
    public boolean isFinished() {
      return stream.available() == 0;
    }

    @Override
    public boolean isReady() {
      return true;
    }

    @Override
    public void setReadListener(ReadListener listener) {
      // Dữ liệu đã nằm sẵn trong bộ nhớ nên không cần cơ chế đọc bất đồng bộ.
      throw new UnsupportedOperationException();
    }
  }
}
