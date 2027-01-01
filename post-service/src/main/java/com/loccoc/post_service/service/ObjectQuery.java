package com.loccoc.post_service.service;

import java.text.Normalizer;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

/** Extract positive object mentions without modifying the text sent to semantic search. */
public final class ObjectQuery {
  private static final Pattern SEPARATORS = Pattern.compile("[^\\p{L}\\p{N}]+");
  private static final Pattern UNSUPPORTED = Pattern.compile(
      "\\b(hoac|hay la|or|without|not|no|except|ngoai tru|tru ra|khong co|khong thay|khong chua|loai tru)\\b");
  private static final Map<String, String> NAMES = new HashMap<>();
  private static final Set<String> AMBIGUOUS = Set.of("cho", "voi", "to", "bo", "o", "ca", "ly");
  private static int maxWords;

  static {
    register("person", "người", "people", "man", "woman", "child", "boy", "girl", "cyclist",
        "rider", "pedestrian", "đàn ông", "phụ nữ", "em bé", "trẻ em");
    register("dog", "dogs", "puppy", "chó", "cún", "con chó", "chú chó");
    register("cat", "cats", "kitten", "mèo", "mèo con");
    register("giraffe", "hươu cao cổ");
    register("elephant", "voi", "con voi", "chú voi");
    register("cow", "bò", "con bò", "cattle");
    register("sheep", "cừu");
    register("horse", "ngựa");
    register("bird", "chim");
    register("zebra", "ngựa vằn");
    register("bear", "gấu");
    register("truck", "xe tải", "xe bán tải", "pickup truck");
    register("car", "cars", "ô tô", "oto", "xe hơi", "xe con", "xe ô tô", "automobile", "sedan", "suv");
    register("bus", "xe buýt", "xe bus");
    register("train", "tàu hoả", "tàu hỏa", "xe lửa");
    register("airplane", "plane", "aircraft", "máy bay");
    register("motorcycle", "xe máy", "mô tô", "xe mô tô", "motorbike", "scooter");
    register("bicycle", "xe đạp", "bike", "bicycles");
    register("boat", "thuyền", "tàu thuyền");
    register("traffic light", "đèn giao thông", "đèn xanh đèn đỏ", "traffic signal");
    register("fire hydrant", "trụ cứu hỏa", "trụ nước chữa cháy");
    register("parking meter", "máy tính tiền đỗ xe", "đồng hồ thu phí đậu xe");
    register("surfboard", "ván lướt sóng");
    register("frisbee", "đĩa ném", "đĩa bay ném tay", "flying disc");
    register("umbrella", "ô che mưa", "cây dù", "chiếc ô");
    register("backpack", "ba lô", "balo", "rucksack");
    register("handbag", "túi xách", "túi đeo tay", "purse");
    register("clock", "đồng hồ");
    register("vase", "lọ hoa", "bình hoa");
    register("flower", "hoa", "flowers");
    register("potted plant", "chậu cây", "cây trồng trong chậu", "houseplant", "flowerpot");
    register("teddy bear", "gấu bông", "gấu nhồi bông");
    register("chair", "ghế", "ghế đơn", "ghế ngồi");
    register("couch", "sofa", "ghế sofa", "ghế dài");
    register("dining table", "bàn ăn");
    register("remote control", "điều khiển", "remote");
    register("cell phone", "điện thoại", "smartphone", "mobile phone", "phone", "cellphone");
    register("keyboard", "bàn phím");
    register("laptop", "máy tính xách tay");
    register("oven", "lò nướng");
    register("toaster", "máy nướng bánh mì", "máy làm bánh mì nướng");
    register("refrigerator", "tủ lạnh", "fridge");
    register("coffee", "cà phê", "cafe");
    register("cup", "cốc", "ly", "cái ly", "mug");
    register("knife", "dao");
    register("fork", "nĩa", "dĩa ăn");
    register("bottle", "chai");
    register("bowl", "bát", "tô", "cái tô");
    register("apple", "táo");
    register("cake", "bánh kem", "bánh ngọt");
    register("broccoli", "bông cải xanh", "súp lơ xanh");
    register("animal", "động vật", "con vật");
    register("vehicle", "xe", "phương tiện đường bộ");
    register("food", "đồ ăn", "món ăn", "thức ăn");
    register("landscape", "phong cảnh", "cảnh thiên nhiên");
  }

  private ObjectQuery() {}

  private static void register(String concept, String... names) {
    add(concept, concept);
    for (String name : names) add(name, concept);
  }

  private static void add(String name, String concept) {
    maxWords = Math.max(maxWords, name.split(" ").length);
    NAMES.put(name, concept);
    String plain = MomentTextMatcher.normalize(name);
    if (!AMBIGUOUS.contains(plain)) NAMES.put(plain, concept);
  }

  private static String clean(String text) {
    String nfc = Normalizer.normalize(text, Normalizer.Form.NFC).toLowerCase(Locale.ROOT);
    return SEPARATORS.matcher(nfc).replaceAll(" ").trim();
  }

  static String label(String name) {
    String key = clean(name);
    return NAMES.getOrDefault(key, key);
  }

  public static Set<String> parse(String text) {
    if (text == null || text.isBlank()) return Set.of();
    String query = clean(text);
    String plain = MomentTextMatcher.normalize(query);
    if (UNSUPPORTED.matcher(plain).find()) return Set.of();
    // Standalone unaccented searches can mean animals. Within sentences these
    // tokens also mean "show me" and "with", so require an unambiguous phrase.
    if (query.equals("cho")) return Set.of("dog");
    if (query.equals("voi")) return Set.of("elephant");
    String[] words = query.split(" ");
    var found = new HashSet<String>();
    for (int start = 0; start < words.length;) {
      int next = start + 1;
      StringBuilder phrase = new StringBuilder();
      String match = null;
      for (int end = start; end < Math.min(words.length, start + maxWords); end++) {
        if (end != start) phrase.append(' ');
        phrase.append(words[end]);
        String name = phrase.toString();
        if (plain.equals(query) && AMBIGUOUS.contains(name)) continue;
        String candidate = NAMES.get(name);
        if (candidate != null) {
          match = candidate;
          next = end + 1;
        }
      }
      if (match != null) found.add(match);
      start = next;
    }
    return Set.copyOf(found);
  }
}
