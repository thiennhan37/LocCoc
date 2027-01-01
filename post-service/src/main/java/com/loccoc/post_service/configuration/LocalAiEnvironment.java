package com.loccoc.post_service.configuration;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.HashMap;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.stream.Stream;
import org.springframework.boot.EnvironmentPostProcessor;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.context.config.ConfigDataEnvironmentPostProcessor;
import org.springframework.core.Ordered;
import org.springframework.core.env.ConfigurableEnvironment;
import org.springframework.core.env.MapPropertySource;

/**
 * Hỗ trợ chạy ở máy cá nhân: lấy các thiết lập AI dùng chung từ file .env của ai-service.
 *
 * <p>Cho kết quả giống script start-post.mjs, nên chạy bằng IDE hay Maven cũng không cần khai báo
 * lại. Không hoạt động ở profile prod/production. Class được đăng ký trong META-INF/spring.factories.
 */
public class LocalAiEnvironment implements EnvironmentPostProcessor, Ordered {

  /** Chỉ lấy đúng các khóa này; những bí mật khác của ai-service (như Gemini key) không được đọc. */
  private static final Set<String> ALLOWED_KEYS =
      Set.of("SEMANTIC_SEARCH_ENABLED", "AI_SERVICE_TOKEN", "AI_ACTOR_SECRET", "EMBEDDING_DIM");

  /** Chạy ngay sau khi Spring đọc xong application.properties, để biết khóa nào đã có giá trị. */
  @Override
  public int getOrder() {
    return ConfigDataEnvironmentPostProcessor.ORDER + 1;
  }

  @Override
  public void postProcessEnvironment(ConfigurableEnvironment env, SpringApplication application) {
    loadDefaults(env, Path.of(System.getProperty("user.dir")));
  }

  static void loadDefaults(ConfigurableEnvironment env, Path cwd) {
    if (!env.getProperty("post.local-ai-config-enabled", Boolean.class, true)
        || isProduction(env)) {
      return;
    }
    Map<String, Object> defaults =
        findAiEnvFile(cwd).map(file -> readAllowedKeys(file, env)).orElse(Map.of());

    // addLast = độ ưu tiên thấp nhất: mọi giá trị khai báo ở nơi khác, kể cả để trống, đều thắng.
    if (!defaults.isEmpty()) {
      env.getPropertySources()
          .addLast(new MapPropertySource("local-ai-protocol-defaults", defaults));
    }
  }

  private static boolean isProduction(ConfigurableEnvironment env) {
    return Arrays.stream(env.getActiveProfiles())
        .anyMatch(profile -> profile.equals("prod") || profile.equals("production"));
  }

  /** Tìm file từ thư mục gốc của repo, hoặc từ bên trong thư mục post-service. */
  private static Optional<Path> findAiEnvFile(Path cwd) {
    return Stream.of(cwd.resolve("ai-service/.env"), cwd.resolve("../ai-service/.env"))
        .filter(Files::isRegularFile)
        .findFirst();
  }

  private static Map<String, Object> readAllowedKeys(Path file, ConfigurableEnvironment env) {
    var values = new HashMap<String, Object>();
    try {
      for (String line : Files.readAllLines(file)) {
        String entry = line.strip().replaceFirst("^export\\s+", "");
        int separator = entry.indexOf('=');
        if (separator < 1) {
          continue;
        }
        String key = entry.substring(0, separator).strip();
        if (!ALLOWED_KEYS.contains(key) || env.containsProperty(key)) {
          continue;
        }
        parseValue(entry.substring(separator + 1).strip())
            .ifPresent(value -> values.put(key, value));
      }
    } catch (IOException e) {
      throw new IllegalStateException("Cannot read local AI protocol defaults");
    }
    return values;
  }

  /** Bỏ dấu nháy bao quanh hoặc phần chú thích phía sau; trả về rỗng nếu thiếu dấu nháy đóng. */
  private static Optional<String> parseValue(String raw) {
    if (raw.startsWith("\"") || raw.startsWith("'")) {
      int closingQuote = raw.indexOf(raw.charAt(0), 1);
      return closingQuote < 1 ? Optional.empty() : Optional.of(raw.substring(1, closingQuote));
    }
    return Optional.of(raw.replaceFirst("\\s+#.*$", "").strip());
  }
}
