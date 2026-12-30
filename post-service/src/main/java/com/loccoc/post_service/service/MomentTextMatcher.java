package com.loccoc.post_service.service;

import java.text.Normalizer;
import java.util.Arrays;
import java.util.Locale;

/**
 * So khớp câu tìm với một đoạn chữ, bỏ qua dấu tiếng Việt và chấp nhận gõ sai vài ký tự. Ví dụ "ca
 * phee" vẫn tìm ra "Cà phê".
 *
 * <p>Điểm chỉ dùng để xếp hạng, không phải là xác suất.
 */
public final class MomentTextMatcher {

  private static final double EXACT = 3;
  private static final double CONTAINS_PHRASE = 2;
  private static final double MATCH_ALL = 1;
  private static final double NO_MATCH = 0;

  /** Số từ lạ được phép xen giữa các từ cần tìm. */
  private static final int MAX_EXTRA_WORDS = 2;

  private MomentTextMatcher() {}

  /** Bỏ dấu, đổi về chữ thường và thay mọi ký tự không phải chữ/số bằng khoảng trắng. */
  static String normalize(String text) {
    if (text == null) {
      return "";
    }
    // NFD tách "ê" thành "e" + dấu mũ, nhờ đó xóa được riêng phần dấu (\p{M}).
    return Normalizer.normalize(text, Normalizer.Form.NFD)
        .replaceAll("\\p{M}+", "")
        .toLowerCase(Locale.ROOT)
        .replace('đ', 'd') // "đ" là một chữ riêng nên NFD không tách được
        .replaceAll("[^\\p{L}\\p{N}]+", " ")
        .trim();
  }

  /** Điểm khớp, 0 nghĩa là không khớp. Câu tìm để trống được coi là khớp với mọi thứ. */
  public static double score(String query, String text) {
    String normalizedQuery = normalize(query);
    String normalizedText = normalize(text);
    if (normalizedQuery.isBlank()) {
      // Câu chỉ gồm ký hiệu như "???" không phải là câu trống: không khớp với gì cả.
      return query.isBlank() ? MATCH_ALL : NO_MATCH;
    }
    if (normalizedText.isBlank()) {
      return NO_MATCH;
    }
    if (normalizedText.equals(normalizedQuery)) {
      return EXACT;
    }
    // Thêm khoảng trắng hai đầu để chỉ khớp trọn từ: "an" không khớp với "bàn".
    if ((" " + normalizedText + " ").contains(" " + normalizedQuery + " ")) {
      return CONTAINS_PHRASE;
    }
    return fuzzyScore(normalizedQuery.split(" "), normalizedText.split(" "));
  }

  /** Thử bắt đầu từ mỗi vị trí trong đoạn chữ và giữ lại điểm cao nhất. */
  private static double fuzzyScore(String[] terms, String[] words) {
    if (terms.length > words.length) {
      return NO_MATCH;
    }
    double best = NO_MATCH;
    for (int start = 0; start < words.length; start++) {
      int edits = totalEdits(terms, words, start);
      if (edits >= 0) {
        best = Math.max(best, 1.0 / (1 + edits));
      }
    }
    return best;
  }

  /**
   * Tổng số lỗi gõ khi khớp tất cả các từ, theo đúng thứ tự, bắt đầu từ {@code start}. Trả về -1 nếu
   * có từ không tìm thấy.
   */
  private static int totalEdits(String[] terms, String[] words, int start) {
    int windowEnd = Math.min(words.length, start + terms.length + MAX_EXTRA_WORDS);
    int position = start;
    int total = 0;
    for (String term : terms) {
      int allowed = allowedEdits(term);
      boolean found = false;
      while (!found && position < windowEnd) {
        int edits = distance(term, words[position++], allowed);
        if (edits <= allowed) {
          total += edits;
          found = true;
        }
      }
      if (!found) {
        return -1;
      }
    }
    return total;
  }

  /** Từ càng ngắn thì càng phải gõ đúng, vì sai một chữ đã thành từ khác. */
  private static int allowedEdits(String term) {
    if (term.length() < 4) {
      return 0;
    }
    return term.length() < 8 ? 1 : 2;
  }

  /**
   * Khoảng cách Damerau-Levenshtein: số thao tác thêm, bớt, thay hoặc đổi chỗ hai ký tự liền nhau để
   * biến {@code a} thành {@code b}. Trả về {@code max + 1} ngay khi biết chắc đã vượt {@code max}.
   *
   * <p>Dùng quy hoạch động, chỉ giữ 3 dòng gần nhất và chỉ tính các ô cách đường chéo không quá
   * {@code max}, vì các ô xa hơn chắc chắn vượt giới hạn.
   */
  private static int distance(String a, String b, int max) {
    int tooFar = max + 1;
    if (a.equals(b)) {
      return 0;
    }
    if (max == 0 || Math.abs(a.length() - b.length()) > max) {
      return tooFar;
    }
    int[] twoRowsAgo = null;
    int[] previous = new int[b.length() + 1];
    for (int j = 0; j < previous.length; j++) {
      previous[j] = j;
    }
    for (int i = 1; i <= a.length(); i++) {
      int[] current = new int[b.length() + 1];
      Arrays.fill(current, tooFar);
      current[0] = i;
      int rowMinimum = tooFar;
      for (int j = Math.max(1, i - max); j <= Math.min(b.length(), i + max); j++) {
        int replaceCost = a.charAt(i - 1) == b.charAt(j - 1) ? 0 : 1;
        int delete = previous[j] + 1;
        int insert = current[j - 1] + 1;
        int replace = previous[j - 1] + replaceCost;
        current[j] = Math.min(delete, Math.min(insert, replace));

        boolean swapped =
            twoRowsAgo != null
                && j > 1
                && a.charAt(i - 1) == b.charAt(j - 2)
                && a.charAt(i - 2) == b.charAt(j - 1);
        if (swapped) {
          current[j] = Math.min(current[j], twoRowsAgo[j - 2] + 1);
        }
        rowMinimum = Math.min(rowMinimum, current[j]);
      }
      if (rowMinimum > max) {
        return tooFar;
      }
      twoRowsAgo = previous;
      previous = current;
    }
    return previous[b.length()];
  }
}
