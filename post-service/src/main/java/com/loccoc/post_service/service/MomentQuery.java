package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.MomentSearch;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import java.text.Normalizer;
import java.time.DateTimeException;
import java.time.DayOfWeek;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.time.temporal.TemporalAdjusters;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Tách thời gian ra khỏi câu tìm kiếm tiếng Việt.
 *
 * <p>Ví dụ "cà phê hôm qua" thành từ khóa "cà phê" và khoảng ngày của hôm qua. Mỗi câu chỉ được chứa
 * một mốc thời gian; có nhiều hơn thì báo lỗi, vì không biết người dùng muốn mốc nào.
 */
public final class MomentQuery {

  /** Người dùng nói "hôm nay" theo giờ Việt Nam. */
  private static final ZoneOffset VIETNAM = ZoneOffset.ofHours(7);

  private static final int MIN_YEAR = 1900;

  /** Ngày dạng 25/12/2025, gồm 3 nhóm: ngày, tháng, năm. */
  private static final String DATE = "(\\d{1,2})/(\\d{1,2})/(\\d{4})";

  private static final Pattern DATE_RANGE =
      Pattern.compile("từ\\s+(?:ngày\\s+)?" + DATE + "\\s+đến\\s+(?:ngày\\s+)?" + DATE);
  private static final Pattern SINGLE_DATE = Pattern.compile("(?:ngày\\s+)?" + DATE);
  private static final Pattern MONTH_OF_YEAR =
      Pattern.compile("tháng\\s+(\\d{1,2})\\s*(?:năm\\s+|/)([0-9]{4})");
  private static final Pattern YEAR = Pattern.compile("năm\\s+([0-9]{4})");

  /** Dấu hiệu cho thấy trong câu vẫn còn sót một mốc thời gian khác. */
  private static final Pattern LEFTOVER_TIME =
      Pattern.compile(
          "hôm (nay|qua)|tuần (trước|này)|tháng (trước|này)|năm (ngoái|nay)"
              + "|ngày\\s+\\d|tháng\\s+\\d|năm\\s+\\d|"
              + DATE);

  /**
   * Khoảng thời gian tìm thấy trong câu.
   *
   * @param phrase đoạn chữ đã khớp, sẽ được cắt khỏi câu
   * @param end ngày kết thúc, không bao gồm chính ngày đó
   */
  private record Period(String phrase, LocalDate start, LocalDate end) {}

  private MomentQuery() {}

  public static MomentSearch resolve(MomentSearch input, Instant now) {
    try {
      return parse(input, now);
    } catch (DateTimeException | NumberFormatException e) {
      // Ngày không tồn tại, ví dụ 31/02/2025.
      throw invalid();
    }
  }

  private static MomentSearch parse(MomentSearch input, Instant now) {
    // Chuẩn hóa NFC để chữ có dấu luôn được viết theo cùng một cách, dù gõ từ thiết bị nào.
    String query = Normalizer.normalize(input.query(), Normalizer.Form.NFC).trim();
    if (hasControlCharacter(query) || isReversed(input.dateFrom(), input.dateTo())) {
      throw invalid();
    }
    // Client đã chọn ngày cụ thể thì ưu tiên lựa chọn đó, không đoán từ câu chữ.
    if (input.dateFrom() != null || input.dateTo() != null) {
      return input;
    }

    LocalDate today = now.atOffset(VIETNAM).toLocalDate();
    String lowerQuery = query.toLowerCase(Locale.forLanguageTag("vi"));
    Period period = findPeriod(lowerQuery, today);
    if (period == null) {
      return withQuery(input, query, null, null);
    }
    if (period.start().getYear() < MIN_YEAR || period.start().getYear() > today.getYear() + 1) {
      throw invalid();
    }

    String remaining = cutOut(query, lowerQuery.indexOf(period.phrase()), period.phrase().length());
    if (LEFTOVER_TIME.matcher(remaining.toLowerCase(Locale.ROOT)).find()) {
      throw invalid();
    }
    Instant from = startOfDay(period.start());
    Instant to = startOfDay(period.end()).minusMillis(1);
    return withQuery(input, remaining, from, to);
  }

  /**
   * Thử lần lượt các mẫu, từ cụ thể đến chung chung. Thứ tự này quan trọng: "từ 1/1/2025 đến
   * 5/1/2025" cũng khớp mẫu một ngày, và "tháng 2 năm 2024" cũng khớp mẫu một năm.
   */
  private static Period findPeriod(String query, LocalDate today) {
    Matcher range = DATE_RANGE.matcher(query);
    if (range.find()) {
      LocalDate first = dateAt(range, 1);
      LocalDate last = dateAt(range, 4);
      if (last.isBefore(first)) {
        throw invalid();
      }
      return new Period(range.group(), first, last.plusDays(1));
    }
    Matcher date = SINGLE_DATE.matcher(query);
    if (date.find()) {
      LocalDate day = dateAt(date, 1);
      return new Period(date.group(), day, day.plusDays(1));
    }
    Matcher month = MONTH_OF_YEAR.matcher(query);
    if (month.find()) {
      LocalDate first =
          LocalDate.of(Integer.parseInt(month.group(2)), Integer.parseInt(month.group(1)), 1);
      return new Period(month.group(), first, first.plusMonths(1));
    }
    Period relative = findRelativePeriod(query, today);
    if (relative != null) {
      return relative;
    }
    Matcher year = YEAR.matcher(query);
    if (year.find()) {
      LocalDate first = LocalDate.of(Integer.parseInt(year.group(1)), 1, 1);
      return new Period(year.group(), first, first.plusYears(1));
    }
    return null;
  }

  /** Các cách nói tương đối. Cùng một đơn vị thì quá khứ ("hôm qua") được xét trước. */
  private static Period findRelativePeriod(String query, LocalDate today) {
    LocalDate monday = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
    LocalDate firstOfMonth = today.withDayOfMonth(1);
    LocalDate firstOfYear = today.withDayOfYear(1);

    if (query.contains("hôm qua")) {
      return new Period("hôm qua", today.minusDays(1), today);
    }
    if (query.contains("hôm nay")) {
      return new Period("hôm nay", today, today.plusDays(1));
    }
    if (query.contains("tuần trước")) {
      return new Period("tuần trước", monday.minusWeeks(1), monday);
    }
    if (query.contains("tuần này")) {
      return new Period("tuần này", monday, monday.plusWeeks(1));
    }
    if (query.contains("tháng trước")) {
      return new Period("tháng trước", firstOfMonth.minusMonths(1), firstOfMonth);
    }
    if (query.contains("tháng này")) {
      return new Period("tháng này", firstOfMonth, firstOfMonth.plusMonths(1));
    }
    if (query.contains("năm ngoái")) {
      return new Period("năm ngoái", firstOfYear.minusYears(1), firstOfYear);
    }
    if (query.contains("năm nay")) {
      return new Period("năm nay", firstOfYear, firstOfYear.plusYears(1));
    }
    return null;
  }

  /** Đọc ngày từ 3 nhóm liên tiếp (ngày, tháng, năm), bắt đầu ở nhóm {@code firstGroup}. */
  private static LocalDate dateAt(Matcher matcher, int firstGroup) {
    return LocalDate.of(
        Integer.parseInt(matcher.group(firstGroup + 2)),
        Integer.parseInt(matcher.group(firstGroup + 1)),
        Integer.parseInt(matcher.group(firstGroup)));
  }

  private static String cutOut(String text, int start, int length) {
    return (text.substring(0, start) + " " + text.substring(start + length))
        .replaceAll("\\s+", " ")
        .trim();
  }

  private static boolean hasControlCharacter(String text) {
    return text.codePoints().anyMatch(c -> c < 32 || c == 127);
  }

  private static boolean isReversed(Instant from, Instant to) {
    return from != null && to != null && from.isAfter(to);
  }

  private static Instant startOfDay(LocalDate date) {
    return date.atStartOfDay().toInstant(VIETNAM);
  }

  private static MomentSearch withQuery(
      MomentSearch input, String query, Instant from, Instant to) {
    return new MomentSearch(
        query, input.limit(), input.albumId(), input.place(), from, to, input.requireSemantic());
  }

  private static AppException invalid() {
    return new AppException(ErrorCode.INVALID_PARAMETER);
  }
}
