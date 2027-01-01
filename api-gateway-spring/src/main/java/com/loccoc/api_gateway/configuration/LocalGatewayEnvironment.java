package com.loccoc.api_gateway.configuration;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import org.springframework.boot.EnvironmentPostProcessor;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.context.config.ConfigDataEnvironmentPostProcessor;
import org.springframework.core.Ordered;
import org.springframework.core.env.ConfigurableEnvironment;
import org.springframework.core.env.MapPropertySource;

/**
 * Hỗ trợ chạy ở máy cá nhân: tự lấy token nội bộ từ file .env của ai-service và auth-service, để
 * không phải chép tay cùng một token vào nhiều nơi.
 *
 * <p>Không hoạt động ở profile prod/production. Giá trị khai báo rõ ràng ở nơi khác luôn được ưu
 * tiên. Class này được đăng ký trong META-INF/spring.factories.
 */
public class LocalGatewayEnvironment implements EnvironmentPostProcessor, Ordered {

  /** File .env cần đọc -> những khóa duy nhất được phép lấy từ file đó. */
  private static final Map<String, Set<String>> FILE_KEYS =
      Map.of(
          "ai-service/.env", Set.of("AI_SERVICE_TOKEN"),
          "auth-service/.env", Set.of("INTERNAL_SERVICE_TOKEN"));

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
    if (!env.getProperty("gateway.local-config-enabled", Boolean.class, true)
        || isProduction(env)) {
      return;
    }
    var defaults = new HashMap<String, Object>();
    FILE_KEYS.forEach(
        (relativePath, allowedKeys) ->
            findFile(cwd, relativePath)
                .ifPresent(file -> readAllowedKeys(file, allowedKeys, env, defaults)));

    // addLast = độ ưu tiên thấp nhất, nên không bao giờ ghi đè cấu hình có sẵn.
    if (!defaults.isEmpty()) {
      env.getPropertySources().addLast(new MapPropertySource("local-gateway-defaults", defaults));
    }
  }

  private static boolean isProduction(ConfigurableEnvironment env) {
    return Arrays.stream(env.getActiveProfiles())
        .anyMatch(profile -> profile.equals("prod") || profile.equals("production"));
  }

  /** Tìm file từ thư mục gốc của repo, hoặc từ bên trong thư mục api-gateway-spring. */
  private static Optional<Path> findFile(Path cwd, String relativePath) {
    return List.of(cwd.resolve(relativePath), cwd.resolve("../" + relativePath)).stream()
        .filter(Files::isRegularFile)
        .findFirst();
  }

  private static void readAllowedKeys(
      Path file,
      Set<String> allowedKeys,
      ConfigurableEnvironment env,
      Map<String, Object> defaults) {
    try {
      for (String line : Files.readAllLines(file)) {
        // Bỏ ký tự BOM (do một số editor trên Windows thêm vào) và từ khóa "export".
        String entry = line.replace("\uFEFF", "").strip().replaceFirst("^export\\s+", "");
        int separator = entry.indexOf('=');
        if (separator < 1) {
          continue;
        }
        String key = entry.substring(0, separator).strip();
        if (!allowedKeys.contains(key) || env.containsProperty(key) || defaults.containsKey(key)) {
          continue;
        }
        parseValue(entry.substring(separator + 1).strip())
            .ifPresent(value -> defaults.put(key, value));
      }
    } catch (IOException e) {
      throw new IllegalStateException("Cannot read local gateway token defaults", e);
    }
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
