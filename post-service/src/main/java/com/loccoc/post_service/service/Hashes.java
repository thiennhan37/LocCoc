package com.loccoc.post_service.service;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;

/** Tính mã băm để nhận biết hai file có cùng nội dung hay không. */
final class Hashes {

  private Hashes() {}

  /** SHA-256 dưới dạng 64 ký tự hex. */
  static String sha256(byte[] bytes) {
    try {
      return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes));
    } catch (NoSuchAlgorithmException e) {
      // Mọi JVM đều bắt buộc có SHA-256 nên thực tế không xảy ra.
      throw new IllegalStateException(e);
    }
  }
}
