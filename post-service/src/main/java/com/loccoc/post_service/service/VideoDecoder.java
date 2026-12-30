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

/**
 * Kiểm tra video MP4/MOV và đọc kích thước, thời lượng mà không cần FFmpeg.
 *
 * <p>File MP4 gồm nhiều "hộp" (box) lồng nhau, mỗi hộp có độ dài và tên 4 ký tự. Ta chỉ cần:
 *
 * <pre>
 * ftyp              loại file (MP4 hay QuickTime), phải đứng đầu
 * mdat              dữ liệu hình và tiếng
 * moov              thông tin mô tả
 *   mvhd            thời lượng của cả phim
 *   trak            một luồng (hình hoặc tiếng), có thể có nhiều
 *     tkhd          kích thước khung hình, góc xoay, thời lượng
 *     mdia
 *       mdhd        thời lượng của luồng
 *       hdlr        cho biết đây là luồng hình ("vide") hay tiếng ("soun")
 * </pre>
 *
 * <p>Các số trong file đều do người dùng kiểm soát, nên mọi vị trí phải được kiểm tra trước khi đọc.
 */
@Component
public class VideoDecoder {

  public record Video(
      byte[] bytes, String contentType, int width, int height, int durationMs) {}

  private static final String MP4 = "video/mp4";
  private static final String QUICKTIME = "video/quicktime";
  private static final Set<String> MP4_BRANDS =
      Set.of(
          "isom", "iso2", "iso3", "iso4", "iso5", "iso6",
          "mp41", "mp42", "avc1", "hvc1", "hev1", "M4V ",
          "3gp4", "3gp5", "3gp6", "mmp4", "msnv", "dash", "f4v ");
  private static final String QUICKTIME_BRAND = "qt  ";

  private static final int MIN_FILE_BYTES = 32;
  private static final int MAX_SIDE = 4096;
  private static final int MAX_TOP_LEVEL_BOXES = 4096;
  private static final int MAX_TRACKS = 16;
  /** Giá trị đặc biệt trong MP4, nghĩa là "không biết thời lượng". */
  private static final long UNKNOWN_DURATION = 0xFFFFFFFFL;

  /** Một hộp: tên, vị trí bắt đầu nội dung và vị trí kết thúc (không bao gồm). */
  private record Box(String type, int payloadStart, int end) {

    int payloadLength() {
      return end - payloadStart;
    }
  }

  private record Movie(
      long movieDurationMs, long videoDurationMs, int width, int height, boolean hasVideo) {}

  private record Track(boolean isVideo, int width, int height, long durationMs) {}

  private record TrackHeader(int width, int height, long durationMs) {}

  private record Timing(long timescale, long duration) {

    long millis() {
      return toMillisCeil(duration, timescale);
    }
  }

  private final long maxDurationMs;
  private final long muxerToleranceMs;

  /**
   * @param muxerToleranceMs phần dư được bỏ qua, vì điện thoại thường quay dài hơn vài chục mili giây
   */
  public VideoDecoder(
      @Value("${post.video-max-duration-ms:7000}") long maxDurationMs,
      @Value("${post.video-muxer-tolerance-ms:200}") long muxerToleranceMs) {
    if (maxDurationMs < 1_000L
        || maxDurationMs > 60_000L
        || muxerToleranceMs < 0L
        || muxerToleranceMs > 1_000L) {
      throw new IllegalArgumentException("Invalid video duration limits");
    }
    this.maxDurationMs = maxDurationMs;
    this.muxerToleranceMs = muxerToleranceMs;
  }

  public Video decode(String base64) {
    if (base64 == null || base64.isBlank()) {
      throw invalid();
    }
    try {
      return inspect(Base64.getDecoder().decode(base64));
    } catch (IllegalArgumentException e) {
      throw invalid();
    }
  }

  /** Kiểm tra cấu trúc file và các giới hạn; trả về thông tin của video nếu hợp lệ. */
  public Video inspect(byte[] bytes) {
    if (bytes == null || bytes.length < MIN_FILE_BYTES) {
      throw invalid();
    }
    if (bytes.length > PhotoStorage.MAX_VIDEO_BYTES) {
      throw new AppException(ErrorCode.REQUEST_TOO_LARGE);
    }

    String contentType = null;
    Movie movie = null;
    boolean hasMediaData = false;
    int boxCount = 0;
    int offset = 0;
    while (offset < bytes.length) {
      Box box = readBox(bytes, offset, bytes.length);
      if (boxCount == 0 && !box.type().equals("ftyp")) {
        throw invalid();
      }
      switch (box.type()) {
        case "ftyp" -> contentType = parseFileType(bytes, box);
        case "mdat" -> hasMediaData |= box.payloadLength() > 0;
        case "moov" -> {
          if (movie != null) {
            throw invalid();
          }
          movie = parseMovie(bytes, box);
        }
        default -> {
          // Các hộp khác (free, wide, uuid, meta...) không ảnh hưởng nên bỏ qua.
        }
      }
      offset = box.end();
      if (++boxCount > MAX_TOP_LEVEL_BOXES) {
        throw invalid();
      }
    }
    if (contentType == null || movie == null || !hasMediaData || !movie.hasVideo()) {
      throw invalid();
    }
    return new Video(
        bytes,
        contentType,
        requireSide(movie.width()),
        requireSide(movie.height()),
        requireDuration(movie));
  }

  /** Nhận diện kiểu video từ nội dung; không nhận ra thì coi là MP4. */
  public static String detectContentType(byte[] bytes) {
    if (bytes == null || bytes.length < 16) {
      return MP4;
    }
    try {
      Box first = readBox(bytes, 0, bytes.length);
      if (first.type().equals("ftyp")) {
        return parseFileType(bytes, first);
      }
    } catch (RuntimeException ignored) {
      // Không đọc được thì dùng giá trị mặc định bên dưới.
    }
    return MP4;
  }

  /** Lấy thời lượng dài nhất được khai báo, để không ai khai gian ở một chỗ mà lọt qua. */
  private int requireDuration(Movie movie) {
    long durationMs = Math.max(movie.movieDurationMs(), movie.videoDurationMs());
    if (durationMs <= 0L || durationMs > maxDurationMs + muxerToleranceMs) {
      throw invalid();
    }
    return (int) Math.min(durationMs, maxDurationMs);
  }

  private static int requireSide(int side) {
    if (side < 1 || side > MAX_SIDE) {
      throw invalid();
    }
    return side;
  }

  // ----- Đọc cấu trúc hộp -----

  /** Đọc phần đầu của hộp tại {@code offset}; hộp không được vượt quá {@code limit}. */
  private static Box readBox(byte[] bytes, int offset, int limit) {
    int available = limit - offset;
    if (offset < 0 || available < 8) {
      throw invalid();
    }
    ByteBuffer buffer = ByteBuffer.wrap(bytes).order(ByteOrder.BIG_ENDIAN);
    long size = Integer.toUnsignedLong(buffer.getInt(offset));
    int headerSize = 8;
    if (size == 1L) {
      // size = 1: độ dài thật nằm ở 8 byte tiếp theo (dùng cho hộp rất lớn).
      if (available < 16) {
        throw invalid();
      }
      size = buffer.getLong(offset + 8);
      headerSize = 16;
    } else if (size == 0L) {
      // size = 0: hộp kéo dài tới hết phần còn lại.
      size = available;
    }
    if (size < headerSize || size > available) {
      throw invalid();
    }
    return new Box(fourChars(bytes, offset + 4), offset + headerSize, offset + (int) size);
  }

  /** ftyp: 4 byte loại chính, 4 byte phiên bản, sau đó là danh sách các loại tương thích. */
  private static String parseFileType(byte[] bytes, Box box) {
    int start = box.payloadStart();
    if (box.payloadLength() < 8) {
      throw invalid();
    }
    String majorBrand = fourChars(bytes, start);
    boolean mp4 = MP4_BRANDS.contains(majorBrand);
    boolean quicktime = QUICKTIME_BRAND.equals(majorBrand);
    for (int at = start + 8; at + 4 <= box.end(); at += 4) {
      String brand = fourChars(bytes, at);
      mp4 |= MP4_BRANDS.contains(brand);
      quicktime |= QUICKTIME_BRAND.equals(brand);
    }
    if (mp4) {
      return MP4;
    }
    if (quicktime) {
      return QUICKTIME;
    }
    throw invalid();
  }

  private static Movie parseMovie(byte[] bytes, Box moov) {
    // Duyệt hai lượt: phải biết đơn vị thời gian (trong mvhd) rồi mới tính được thời lượng của trak.
    Timing timing = null;
    for (int at = moov.payloadStart(); at < moov.end(); ) {
      Box box = readBox(bytes, at, moov.end());
      if (box.type().equals("mvhd")) {
        timing = parseTiming(bytes, box);
      }
      at = box.end();
    }
    if (timing == null) {
      throw invalid();
    }

    int trackCount = 0;
    boolean hasVideo = false;
    int width = 0;
    int height = 0;
    long videoDurationMs = 0L;
    for (int at = moov.payloadStart(); at < moov.end(); ) {
      Box box = readBox(bytes, at, moov.end());
      if (box.type().equals("trak")) {
        if (++trackCount > MAX_TRACKS) {
          throw invalid();
        }
        Track track = parseTrack(bytes, box, timing.timescale());
        if (track.isVideo()) {
          hasVideo = true;
          width = track.width();
          height = track.height();
          videoDurationMs = Math.max(videoDurationMs, track.durationMs());
        }
      }
      at = box.end();
    }
    return new Movie(timing.millis(), videoDurationMs, width, height, hasVideo);
  }

  private static Track parseTrack(byte[] bytes, Box trak, long movieTimescale) {
    TrackHeader header = null;
    boolean isVideo = false;
    long mediaDurationMs = 0L;
    for (int at = trak.payloadStart(); at < trak.end(); ) {
      Box box = readBox(bytes, at, trak.end());
      if (box.type().equals("tkhd")) {
        header = parseTrackHeader(bytes, box, movieTimescale);
      } else if (box.type().equals("mdia")) {
        for (int inner = box.payloadStart(); inner < box.end(); ) {
          Box child = readBox(bytes, inner, box.end());
          if (child.type().equals("mdhd")) {
            mediaDurationMs = parseTiming(bytes, child).millis();
          } else if (child.type().equals("hdlr")) {
            isVideo |= isVideoHandler(bytes, child);
          }
          inner = child.end();
        }
      }
      at = box.end();
    }
    if (header == null) {
      if (isVideo) {
        throw invalid();
      }
      return new Track(false, 0, 0, mediaDurationMs);
    }
    return new Track(
        isVideo,
        header.width(),
        header.height(),
        Math.max(header.durationMs(), mediaDurationMs));
  }

  /** hdlr: 4 byte phiên bản và cờ, 4 byte dành riêng, rồi tới 4 ký tự cho biết loại luồng. */
  private static boolean isVideoHandler(byte[] bytes, Box hdlr) {
    if (hdlr.payloadLength() < 12) {
      throw invalid();
    }
    return fourChars(bytes, hdlr.payloadStart() + 8).equals("vide");
  }

  /** tkhd có hai phiên bản: bản 0 dùng số 32 bit, bản 1 dùng số 64 bit nên các vị trí lệch nhau. */
  private static TrackHeader parseTrackHeader(byte[] bytes, Box box, long movieTimescale) {
    int start = box.payloadStart();
    ByteBuffer buffer = ByteBuffer.wrap(bytes).order(ByteOrder.BIG_ENDIAN);
    long duration;
    int afterDuration;
    switch (versionOf(bytes, box)) {
      case 0 -> {
        requireLength(box, 84);
        duration = require32BitDuration(buffer.getInt(start + 20));
        afterDuration = start + 24;
      }
      case 1 -> {
        requireLength(box, 96);
        duration = require64BitDuration(buffer.getLong(start + 28));
        afterDuration = start + 36;
      }
      default -> throw invalid();
    }

    // Ma trận biến đổi [a b; c d] cho biết góc xoay khi hiển thị. Nếu a = d = 0 còn b, c khác 0 thì
    // video bị xoay 90 hoặc 270 độ, nên chiều rộng và chiều cao phải đổi chỗ.
    int a = buffer.getInt(afterDuration + 16);
    int b = buffer.getInt(afterDuration + 20);
    int c = buffer.getInt(afterDuration + 28);
    int d = buffer.getInt(afterDuration + 32);
    boolean rotated = a == 0 && b != 0 && c != 0 && d == 0;

    // Kích thước ở dạng số thực 16.16: 16 bit cao là phần nguyên.
    int rawWidth = buffer.getInt(afterDuration + 52) >>> 16;
    int rawHeight = buffer.getInt(afterDuration + 56) >>> 16;
    return new TrackHeader(
        rotated ? rawHeight : rawWidth,
        rotated ? rawWidth : rawHeight,
        toMillisCeil(duration, movieTimescale));
  }

  /** mvhd và mdhd có phần đầu giống nhau: số đơn vị thời gian trong một giây, rồi tới thời lượng. */
  private static Timing parseTiming(byte[] bytes, Box box) {
    int start = box.payloadStart();
    ByteBuffer buffer = ByteBuffer.wrap(bytes).order(ByteOrder.BIG_ENDIAN);
    long timescale;
    long duration;
    switch (versionOf(bytes, box)) {
      case 0 -> {
        requireLength(box, 20);
        timescale = Integer.toUnsignedLong(buffer.getInt(start + 12));
        duration = require32BitDuration(buffer.getInt(start + 16));
      }
      case 1 -> {
        requireLength(box, 32);
        timescale = Integer.toUnsignedLong(buffer.getInt(start + 20));
        duration = require64BitDuration(buffer.getLong(start + 24));
      }
      default -> throw invalid();
    }
    if (timescale == 0L) {
      throw invalid();
    }
    return new Timing(timescale, duration);
  }

  private static int versionOf(byte[] bytes, Box box) {
    requireLength(box, 4);
    return bytes[box.payloadStart()] & 0xFF;
  }

  private static void requireLength(Box box, int minimum) {
    if (box.payloadLength() < minimum) {
      throw invalid();
    }
  }

  private static long require32BitDuration(int raw) {
    long duration = Integer.toUnsignedLong(raw);
    if (duration == UNKNOWN_DURATION) {
      throw invalid();
    }
    return duration;
  }

  private static long require64BitDuration(long duration) {
    if (duration < 0L) {
      throw invalid();
    }
    return duration;
  }

  /** Đổi sang mili giây, làm tròn lên. Dùng BigInteger vì phép nhân có thể tràn số long. */
  private static long toMillisCeil(long duration, long timescale) {
    if (duration <= 0L || timescale <= 0L) {
      return 0L;
    }
    BigInteger scale = BigInteger.valueOf(timescale);
    BigInteger millis =
        BigInteger.valueOf(duration)
            .multiply(BigInteger.valueOf(1_000L))
            .add(scale.subtract(BigInteger.ONE))
            .divide(scale);
    return millis.min(BigInteger.valueOf(Long.MAX_VALUE)).longValue();
  }

  private static String fourChars(byte[] bytes, int at) {
    return new String(bytes, at, 4, StandardCharsets.ISO_8859_1);
  }

  private static AppException invalid() {
    return new AppException(ErrorCode.INVALID_PARAMETER);
  }
}
