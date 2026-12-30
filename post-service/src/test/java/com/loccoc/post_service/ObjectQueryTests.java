package com.loccoc.post_service;

import com.loccoc.post_service.service.ObjectQuery;
import java.text.Normalizer;
import org.junit.jupiter.api.Test;
import static org.assertj.core.api.Assertions.assertThat;

class ObjectQueryTests {
  @Test void longestPhrasesAndUnicode() {
    var decomposed = Normalizer.normalize("Cho mình xem ảnh xe đạp với cún nhé", Normalizer.Form.NFD);
    assertThat(ObjectQuery.parse(decomposed)).containsExactlyInAnyOrder("bicycle", "dog");
    assertThat(ObjectQuery.parse("xe tải và ô tô con")).containsExactlyInAnyOrder("truck", "car");
    assertThat(ObjectQuery.parse("A cyclist with two dogs")).containsExactlyInAnyOrder("person", "dog");
    assertThat(ObjectQuery.parse("Cà phê, cà phê!")).containsExactly("coffee");
  }

  @Test void distinguishRequestsAndAnimalNames() {
    assertThat(ObjectQuery.parse("Cho mình xem ảnh có máy bay nhé")).containsExactly("airplane");
    assertThat(ObjectQuery.parse("cho xem anh xe may voi")).containsExactly("motorcycle");
    assertThat(ObjectQuery.parse("tim con cho voi con voi")).containsExactlyInAnyOrder("dog", "elephant");
    assertThat(ObjectQuery.parse("chó với voi")).containsExactlyInAnyOrder("dog", "elephant");
    assertThat(ObjectQuery.parse("Có hình nào chụp mèo không nhỉ?")).containsExactly("cat");
    assertThat(ObjectQuery.parse("Tìm giúp mình mấy tấm có cún với")).containsExactly("dog");
  }

  @Test void unsupportedOrAmbiguousIntentKeepsBaseline() {
    for (String text : new String[]{"", "đường phố không có xe", "cat without a dog", "chó hoặc mèo",
        "khong co nguoi", "dog or cat", "catalog", "một ngày đáng nhớ"}) {
      assertThat(ObjectQuery.parse(text)).as(text).isEmpty();
    }
  }
}
