package com.loccoc.post_service.service;

import jakarta.annotation.PreDestroy;
import java.time.Duration;
import java.util.List;
import java.util.Properties;
import java.util.Set;
import java.util.UUID;
import org.apache.kafka.clients.consumer.ConsumerConfig;
import org.apache.kafka.clients.consumer.KafkaConsumer;
import org.apache.kafka.common.serialization.StringDeserializer;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.env.Environment;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Nghe sự kiện tài khoản từ Kafka; khi một tài khoản bị xóa thì xóa toàn bộ bài của người đó.
 *
 * <p>Chỉ xác nhận (commit) với Kafka sau khi đã xử lý xong. Nếu lỗi giữa chừng, sự kiện sẽ được nhận
 * lại; việc xóa lặp lại không gây hại gì.
 */
@Component
public class PostAccountEvents {

  private static final Logger LOG = LoggerFactory.getLogger(PostAccountEvents.class);

  private static final int MAX_EVENT_CHARS = 65_536;
  /** Số nguyên lớn nhất mà JavaScript biểu diễn chính xác; nơi phát sự kiện chạy trên Node.js. */
  private static final long MAX_SAFE_INTEGER = 9_007_199_254_740_991L;
  private static final Set<String> KNOWN_STATUSES =
      Set.of("active", "deleted", "suspended", "pending_verification");

  private final PostAccounts accounts;
  private final Environment env;
  private final JsonMapper json = JsonMapper.builder().build();
  private KafkaConsumer<String, String> consumer;

  public PostAccountEvents(PostAccounts accounts, Environment env) {
    this.accounts = accounts;
    this.env = env;
  }

  @Scheduled(fixedDelay = 1000)
  public synchronized void poll() {
    if (!env.getProperty("post.account-events-enabled", Boolean.class, true)) {
      return;
    }
    try {
      if (consumer == null) {
        consumer = createConsumer();
        consumer.subscribe(
            List.of(env.getProperty("post.account-events-topic", "account.events")));
      }
      var records = consumer.poll(Duration.ofMillis(100));
      for (var record : records) {
        apply(record.value());
      }
      if (!records.isEmpty()) {
        consumer.commitSync(Duration.ofSeconds(5));
      }
    } catch (RuntimeException failure) {
      // Đóng consumer để lần sau kết nối lại và đọc tiếp từ vị trí đã commit, không bỏ sót sự kiện.
      close();
      LOG.warn("Account event processing unavailable; retrying without advancing offsets");
    }
  }

  /** Xử lý một sự kiện. Sai định dạng thì báo lỗi, không đoán ý. */
  public void apply(String body) {
    if (body == null || body.length() > MAX_EVENT_CHARS) {
      throw invalid();
    }
    JsonNode event = json.readTree(body);
    JsonNode data = event.path("data");
    UUID owner = UUID.fromString(data.path("id").asText());
    long version = requireVersion(event, data);
    String status = data.path("status").asText();
    if (!"ACCOUNT_CHANGED".equals(event.path("eventType").asText())
        || !owner.toString().equals(event.path("aggregateId").asText())
        || !KNOWN_STATUSES.contains(status)) {
      throw invalid();
    }
    if (status.equals("deleted")) {
      accounts.delete(owner, version);
    }
  }

  @PreDestroy
  public synchronized void close() {
    if (consumer == null) {
      return;
    }
    try {
      consumer.close(Duration.ofSeconds(1));
    } finally {
      consumer = null;
    }
  }

  /** Phiên bản được ghi ở hai nơi trong sự kiện và phải giống nhau. */
  private static long requireVersion(JsonNode event, JsonNode data) {
    JsonNode outer = event.path("version");
    JsonNode inner = data.path("version");
    if (!outer.isIntegralNumber() || !inner.isIntegralNumber()) {
      throw invalid();
    }
    long version = outer.asLong();
    if (version < 1 || version > MAX_SAFE_INTEGER || inner.asLong() != version) {
      throw invalid();
    }
    return version;
  }

  private KafkaConsumer<String, String> createConsumer() {
    var config = new Properties();
    config.put(
        ConsumerConfig.BOOTSTRAP_SERVERS_CONFIG,
        env.getProperty("post.kafka-brokers", "127.0.0.1:9092"));
    config.put(
        ConsumerConfig.GROUP_ID_CONFIG,
        env.getProperty("post.account-consumer-group", "post-service-accounts-v1"));
    // Tự commit bằng tay sau khi xử lý xong.
    config.put(ConsumerConfig.ENABLE_AUTO_COMMIT_CONFIG, "false");
    // Lần chạy đầu tiên đọc từ sự kiện cũ nhất, để không bỏ sót tài khoản đã xóa trước đó.
    config.put(ConsumerConfig.AUTO_OFFSET_RESET_CONFIG, "earliest");
    config.put(ConsumerConfig.KEY_DESERIALIZER_CLASS_CONFIG, StringDeserializer.class);
    config.put(ConsumerConfig.VALUE_DESERIALIZER_CLASS_CONFIG, StringDeserializer.class);
    config.put(ConsumerConfig.MAX_POLL_RECORDS_CONFIG, "10");
    config.put(ConsumerConfig.DEFAULT_API_TIMEOUT_MS_CONFIG, "5000");
    return new KafkaConsumer<>(config);
  }

  private static IllegalArgumentException invalid() {
    return new IllegalArgumentException("Invalid account event");
  }
}
