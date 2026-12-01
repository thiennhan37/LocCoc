package com.loccoc.post_service.service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.math.BigInteger;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.Set;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

@Component
public class VideoDecoder {
  public static final int MAX_VIDEO_BYTES = 15 * 1024 * 1024;
  public static final long DEFAULT_MAX_DURATION_MS = 7_000L;
  public static final long DEFAULT_MUXER_TOLERANCE_MS = 200L;

  private static final Set<String> MP4_BRANDS = Set.of(
      "isom", "iso2", "iso3", "iso4", "iso5", "iso6",
      "mp41", "mp42", "avc1", "hvc1", "hev1", "M4V ",
      "3gp4", "3gp5", "3gp6", "mmp4", "msnv", "dash", "f4v ");
  private static final String QUICKTIME_BRAND = "qt  ";

  public record Video(byte[] bytes, String contentType, int width, int height, int durationMs) {}

  private final long maxDurationMs;
  private final long muxerToleranceMs;

  public VideoDecoder(
      @Value("${post.video-max-duration-ms:7000}") long maxDurationMs,
      @Value("${post.video-muxer-tolerance-ms:200}") long muxerToleranceMs) {
    if (maxDurationMs < 1_000L || maxDurationMs > 60_000L || muxerToleranceMs < 0L || muxerToleranceMs > 1_000L) {
      throw new IllegalArgumentException("Invalid video duration limits");
    }
    this.maxDurationMs = maxDurationMs;
    this.muxerToleranceMs = muxerToleranceMs;
  }

  public Video decode(String base64) {
    if (base64 == null || base64.isBlank()) throw invalid();
    final byte[] bytes;
    try {
      bytes = Base64.getDecoder().decode(base64);
    } catch (IllegalArgumentException e) {
      throw invalid();
    }
    return inspect(bytes);
  }

  public Video inspect(byte[] bytes) {
    if (bytes == null || bytes.length < 32) throw invalid();
    if (bytes.length > MAX_VIDEO_BYTES) throw new AppException(ErrorCode.REQUEST_TOO_LARGE);

    String contentType = null;
    boolean hasMoov = false;
    boolean hasMdat = false;
    ParsedMoov moov = null;

    int offset = 0;
    int boxIndex = 0;
    while (offset < bytes.length) {
      Box box = readBox(bytes, offset, bytes.length);
      if (boxIndex == 0 && !"ftyp".equals(box.type())) {
        throw invalid();
      }
      switch (box.type()) {
        case "ftyp" -> contentType = parseFtyp(bytes, box.payloadStart(), box.end());
        case "mdat" -> {
          if (box.end() - box.payloadStart() > 0) hasMdat = true;
        }
        case "moov" -> {
          if (hasMoov) throw invalid();
          hasMoov = true;
          moov = parseMoov(bytes, box.payloadStart(), box.end());
        }
        default -> { /* Skip free/wide/uuid/meta top-level boxes safely. */ }
      }
      offset = box.end();
      boxIndex++;
      if (boxIndex > 4096) throw invalid();
    }

    if (contentType == null || !hasMoov || !hasMdat || moov == null || !moov.hasVideoTrack()) {
      throw invalid();
    }
    long effectiveDurationMs = Math.max(moov.movieDurationMs(), moov.videoDurationMs());
    if (effectiveDurationMs <= 0L || effectiveDurationMs > maxDurationMs + muxerToleranceMs) {
      throw invalid();
    }
    if (moov.width() < 1 || moov.width() > 4096 || moov.height() < 1 || moov.height() > 4096) {
      throw invalid();
    }
    int normalizedDurationMs = (int) Math.min(effectiveDurationMs, maxDurationMs);
    return new Video(bytes, contentType, moov.width(), moov.height(), normalizedDurationMs);
  }

  public static String detectContentType(byte[] bytes) {
    if (bytes == null || bytes.length < 16) return "video/mp4";
    try {
      Box first = readBox(bytes, 0, bytes.length);
      if ("ftyp".equals(first.type())) {
        return parseFtyp(bytes, first.payloadStart(), first.end());
      }
    } catch (RuntimeException ignored) {
    }
    return "video/mp4";
  }

  private record Box(String type, int payloadStart, int end) {}

  private static Box readBox(byte[] bytes, int offset, int limit) {
    if (offset < 0 || limit - offset < 8) throw invalidStatic();
    ByteBuffer buf = ByteBuffer.wrap(bytes, offset, limit - offset).order(ByteOrder.BIG_ENDIAN);
    long size = Integer.toUnsignedLong(buf.getInt(offset));
    String type = new String(bytes, offset + 4, 4, StandardCharsets.ISO_8859_1);
    int headerSize = 8;
    if (size == 1L) {
      if (limit - offset < 16) throw invalidStatic();
      size = buf.getLong(offset + 8);
      headerSize = 16;
    } else if (size == 0L) {
      size = limit - offset;
    }
    if (size < headerSize || size > limit - offset) throw invalidStatic();
    return new Box(type, offset + headerSize, offset + (int) size);
  }

  private static String parseFtyp(byte[] bytes, int start, int end) {
    if (end - start < 8) throw invalidStatic();
    String major = new String(bytes, start, 4, StandardCharsets.ISO_8859_1);
    boolean mp4 = MP4_BRANDS.contains(major);
    boolean qt = QUICKTIME_BRAND.equals(major);
    for (int at = start + 8; at + 4 <= end; at += 4) {
      String compatible = new String(bytes, at, 4, StandardCharsets.ISO_8859_1);
      if (MP4_BRANDS.contains(compatible)) mp4 = true;
      if (QUICKTIME_BRAND.equals(compatible)) qt = true;
    }
    if (mp4) return "video/mp4";
    if (qt) return "video/quicktime";
    throw invalidStatic();
  }

  private record ParsedMoov(
      long movieDurationMs,
      long videoDurationMs,
      int width,
      int height,
      boolean hasVideoTrack) {}

  private ParsedMoov parseMoov(byte[] bytes, int start, int end) {
    long movieTimescale = 0L;
    long movieDurationMs = 0L;
    boolean hasMvhd = false;

    int trakCount = 0;
    boolean hasVideo = false;
    int videoWidth = 0;
    int videoHeight = 0;
    long maxVideoTrackDurationMs = 0L;

    // First pass for mvhd so movie timescale is known for tkhd duration calculation.
    int at = start;
    while (at < end) {
      Box box = readBox(bytes, at, end);
      if ("mvhd".equals(box.type())) {
        long[] tsAndDur = parseHeaderTiming(bytes, box.payloadStart(), box.end());
        movieTimescale = tsAndDur[0];
        movieDurationMs = toMillisCeil(tsAndDur[1], tsAndDur[0]);
        hasMvhd = true;
      }
      at = box.end();
    }
    if (!hasMvhd || movieTimescale <= 0L) throw invalid();

    at = start;
    while (at < end) {
      Box box = readBox(bytes, at, end);
      if ("trak".equals(box.type())) {
        if (++trakCount > 16) throw invalid();
        ParsedTrak trak = parseTrak(bytes, box.payloadStart(), box.end(), movieTimescale);
        if (trak.isVideo()) {
          hasVideo = true;
          videoWidth = trak.width();
          videoHeight = trak.height();
          maxVideoTrackDurationMs = Math.max(maxVideoTrackDurationMs, trak.durationMs());
        }
      }
      at = box.end();
    }
    return new ParsedMoov(movieDurationMs, maxVideoTrackDurationMs, videoWidth, videoHeight, hasVideo);
  }

  private record ParsedTrak(boolean isVideo, int width, int height, long durationMs) {}

  private ParsedTrak parseTrak(byte[] bytes, int start, int end, long movieTimescale) {
    boolean hasTkhd = false;
    int width = 0;
    int height = 0;
    long tkhdDurationMs = 0L;
    boolean isVideo = false;
    long mdhdDurationMs = 0L;

    int at = start;
    while (at < end) {
      Box box = readBox(bytes, at, end);
      if ("tkhd".equals(box.type())) {
        int p = box.payloadStart();
        int len = box.end() - p;
        if (len < 4) throw invalid();
        int version = bytes[p] & 0xFF;
        ByteBuffer buf = ByteBuffer.wrap(bytes, p, len).order(ByteOrder.BIG_ENDIAN);
        long rawDuration;
        int afterDuration;
        if (version == 0) {
          if (len < 84) throw invalid();
          rawDuration = Integer.toUnsignedLong(buf.getInt(p + 20));
          if (rawDuration == 0xFFFFFFFFL) throw invalid();
          afterDuration = p + 24;
        } else if (version == 1) {
          if (len < 96) throw invalid();
          rawDuration = buf.getLong(p + 28);
          if (rawDuration < 0L) throw invalid();
          afterDuration = p + 36;
        } else {
          throw invalid();
        }
        tkhdDurationMs = rawDuration > 0L ? toMillisCeil(rawDuration, movieTimescale) : 0L;
        int a = buf.getInt(afterDuration + 16);
        int b = buf.getInt(afterDuration + 20);
        int c = buf.getInt(afterDuration + 28);
        int d = buf.getInt(afterDuration + 32);
        int rawW = (int) (Integer.toUnsignedLong(buf.getInt(afterDuration + 52)) >>> 16);
        int rawH = (int) (Integer.toUnsignedLong(buf.getInt(afterDuration + 56)) >>> 16);
        boolean rotated90 = a == 0 && b != 0 && c != 0 && d == 0;
        width = rotated90 ? rawH : rawW;
        height = rotated90 ? rawW : rawH;
        hasTkhd = true;
      } else if ("mdia".equals(box.type())) {
        int m = box.payloadStart();
        while (m < box.end()) {
          Box sub = readBox(bytes, m, box.end());
          if ("mdhd".equals(sub.type())) {
            long[] tsAndDur = parseHeaderTiming(bytes, sub.payloadStart(), sub.end());
            mdhdDurationMs = toMillisCeil(tsAndDur[1], tsAndDur[0]);
          } else if ("hdlr".equals(sub.type())) {
            if (sub.end() - sub.payloadStart() < 12) throw invalid();
            String handler = new String(bytes, sub.payloadStart() + 8, 4, StandardCharsets.ISO_8859_1);
            if ("vide".equals(handler)) isVideo = true;
          }
          m = sub.end();
        }
      }
      at = box.end();
    }
    if (isVideo && !hasTkhd) throw invalid();
    return new ParsedTrak(isVideo, width, height, Math.max(tkhdDurationMs, mdhdDurationMs));
  }

  private long[] parseHeaderTiming(byte[] bytes, int start, int end) {
    int len = end - start;
    if (len < 4) throw invalid();
    int version = bytes[start] & 0xFF;
    ByteBuffer buf = ByteBuffer.wrap(bytes, start, len).order(ByteOrder.BIG_ENDIAN);
    long timescale;
    long duration;
    if (version == 0) {
      if (len < 20) throw invalid();
      timescale = Integer.toUnsignedLong(buf.getInt(start + 12));
      duration = Integer.toUnsignedLong(buf.getInt(start + 16));
      if (duration == 0xFFFFFFFFL) throw invalid();
    } else if (version == 1) {
      if (len < 32) throw invalid();
      timescale = Integer.toUnsignedLong(buf.getInt(start + 20));
      duration = buf.getLong(start + 24);
      if (duration < 0L) throw invalid();
    } else {
      throw invalid();
    }
    if (timescale <= 0L) throw invalid();
    return new long[] {timescale, duration};
  }

  private static long toMillisCeil(long duration, long timescale) {
    if (duration <= 0L || timescale <= 0L) return 0L;
    BigInteger num = BigInteger.valueOf(duration).multiply(BigInteger.valueOf(1_000L))
        .add(BigInteger.valueOf(timescale - 1L));
    BigInteger ms = num.divide(BigInteger.valueOf(timescale));
    return ms.compareTo(BigInteger.valueOf(Long.MAX_VALUE)) > 0 ? Long.MAX_VALUE : ms.longValue();
  }

  private AppException invalid() {
    return invalidStatic();
  }

  private static AppException invalidStatic() {
    return new AppException(ErrorCode.INVALID_PARAMETER);
  }
}
