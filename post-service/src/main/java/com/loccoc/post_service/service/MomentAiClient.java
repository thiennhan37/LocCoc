package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.MomentSearch;
import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.entity.Post;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Base64;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.TimeUnit;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.env.Environment;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Gọi ai-service để tìm ảnh theo nội dung: đánh chỉ mục, mô tả ảnh, tìm kiếm và xóa chỉ mục;
 * và để kiểm duyệt bình luận.
 *
 * <p>Mỗi lời gọi mang hai lớp xác thực: token chung giữa các service, và một "giấy phép" ký riêng
 * cho đúng một người dùng và một thao tác (xem {@link #capability}).
 */
@Component
public class MomentAiClient {

  /** AI không dùng được, kèm lý do an toàn để báo cho client. */
  public static class Unavailable extends IllegalStateException {

    private final String reason;

    public Unavailable(String reason) {
      super(reason);
      this.reason = reason;
    }

    public String reason() {
      return reason;
    }
  }

  /**
   * Một ảnh khớp với câu tìm kiếm.
   *
   * @param score độ giống do ai-service chấm, null nếu không có
   */
  public record Hit(UUID assetId, int assetVersion, Double score) {

    public Hit(UUID assetId, int assetVersion) {
      this(assetId, assetVersion, null);
    }
  }

  /** Kết quả kiểm duyệt: có dự đoán, hoặc lý do không lấy được dự đoán. */
  public sealed interface ModerationResult permits CommentPrediction, PredictionFailure {}

  public enum PredictionFailure implements ModerationResult {
    AI_UNAVAILABLE,
    MODEL_VERSION_MISMATCH,
    INVALID_PREDICTION
  }

  /**
   * @param label nhãn có xác suất cao nhất
   * @param truncated bình luận quá dài nên mô hình chỉ đọc được phần đầu
   * @param json phản hồi gốc, lưu lại để người duyệt đối chiếu
   */
  public record CommentPrediction(
      CommentDisplayLevel label,
      double confidence,
      double hateScore,
      boolean truncated,
      String json)
      implements ModerationResult {}

  /**
   * Một lời gọi tới ai-service.
   *
   * @param operation thao tác được ghi trong giấy phép
   * @param metadata thông tin đi kèm ảnh; null nếu body là JSON
   */
  private record Call(
      UUID owner,
      String operation,
      String method,
      String path,
      byte[] body,
      Map<String, Object> metadata) {}

  private static final Logger LOG = LoggerFactory.getLogger(MomentAiClient.class);

  private static final String UNAVAILABLE = "SEMANTIC_UNAVAILABLE";

  /** Các mã lỗi của ai-service được phép báo ra ngoài; mã lạ sẽ thay bằng mã chung. */
  private static final Set<String> SAFE_REASONS =
      Set.of(
          "SEMANTIC_DISABLED",
          UNAVAILABLE,
          "SEMANTIC_CONFIGURATION_ERROR",
          "QUERY_TRANSLATION_UNAVAILABLE",
          "QUERY_TRANSLATION_CONFIGURATION_ERROR",
          "PROVIDER_QUOTA_EXHAUSTED",
          "PROVIDER_RATE_LIMITED",
          "PROVIDER_TIMEOUT",
          "PROVIDER_UNAVAILABLE",
          "PROVIDER_CONFIGURATION_ERROR",
          "QUOTA_UNAVAILABLE",
          "OWNER_RATE_LIMITED",
          "INDEX_UNAVAILABLE",
          "INDEX_SCHEMA_MISMATCH");

  private static final String MODERATION = "moderation";

  /** Các ngưỡng điểm được đo riêng cho mô hình này, nên phiên bản khác không được chấp nhận. */
  private static final String MODERATION_MODEL =
      "loccoc-hsd-v1.2@visobert-v12-colab-10e-01-epoch-02";

  private static final int DEFAULT_EMBEDDING_DIM = 768;
  private static final Set<Integer> EMBEDDING_DIMS = Set.of(768, 1536, 3072);
  private static final int MIN_SECRET_LENGTH = 32;
  private static final int MAX_RESPONSE_BYTES = 128 * 1024;
  private static final int MAX_HITS = 200;
  private static final int CAPABILITY_LIFETIME_SECONDS = 45;
  private static final Duration SEARCH_TIMEOUT = Duration.ofSeconds(10);
  private static final Duration ASSET_TIMEOUT = Duration.ofSeconds(12);
  private static final Duration DESCRIBE_TIMEOUT = Duration.ofSeconds(25);
  private static final Duration MODERATION_TIMEOUT = Duration.ofSeconds(3);

  private final Environment env;
  private final JsonMapper json = JsonMapper.builder().build();
  private final HttpClient http =
      HttpClient.newBuilder()
          .connectTimeout(Duration.ofSeconds(3))
          .followRedirects(HttpClient.Redirect.NEVER)
          .build();

  public MomentAiClient(Environment env) {
    this.env = env;
    if (!EMBEDDING_DIMS.contains(embeddingDim())) {
      throw new IllegalArgumentException("Unsupported embedding dimension");
    }
    LOG.info(
        "Semantic search enabled={} profile={} credentialsConfigured={}",
        enabled(),
        profile(),
        serviceToken().length() >= MIN_SECRET_LENGTH
            && actorSecret().length() >= MIN_SECRET_LENGTH);
  }

  public boolean enabled() {
    return env.getProperty("post.semantic-enabled", Boolean.class, false);
  }

  /**
   * Tên cấu hình AI đang dùng. Vector tạo bởi cấu hình khác nhau không so sánh được với nhau, nên hai
   * service phải có cùng profile.
   */
  public String profile() {
    return "gemini2-d" + embeddingDim() + "-imgv1-queryv1";
  }

  /** Tìm ảnh của một người theo nội dung. Kết quả chỉ là gợi ý, nơi gọi phải kiểm tra lại quyền. */
  public List<Hit> search(UUID owner, MomentSearch query) {
    var body = new HashMap<String, Object>();
    // Câu tìm chỉ có thời gian ("hôm qua") sẽ rỗng sau khi tách ngày: thay bằng từ chung chung.
    body.put("query", query.query().isBlank() ? "ảnh" : query.query());
    body.put("limit", MAX_HITS);
    body.put("album_id", query.albumId());
    body.put("place", query.place());
    body.put("date_from", query.dateFrom());
    body.put("date_to", query.dateTo());

    JsonNode result =
        send(
            new Call(
                owner, "search", "POST", "/internal/search", json.writeValueAsBytes(body), null));
    requireSameProfile(result);
    JsonNode items = result.path("items");
    if (!items.isArray() || items.size() > MAX_HITS) {
      throw unavailable();
    }
    return parseHits(items);
  }

  /** Gửi ảnh sang để tạo chỉ mục. */
  public void index(Post post, byte[] jpeg) {
    var metadata = new HashMap<String, Object>();
    metadata.put("capturedAt", post.captured().toString());
    metadata.put("albumId", post.getAlbumId());
    metadata.put("place", post.getPlace());

    UUID asset = post.asset();
    int version = post.getAssetVersion();
    JsonNode result =
        send(
            new Call(
                post.getOwnerId(),
                "index:" + asset + ":" + version,
                "PUT",
                "/internal/assets/" + asset + "/" + version,
                jpeg,
                metadata));
    requireSameProfile(result);
    requireStatus(result, "ready");
  }

  /** Nhờ AI liệt kê những gì có trong ảnh. */
  public VisualLabels describe(Post post, byte[] jpeg) {
    UUID asset = post.asset();
    int version = post.getAssetVersion();
    JsonNode result =
        send(
            new Call(
                post.getOwnerId(),
                "describe-v1:" + asset + ":" + version,
                "PUT",
                "/internal/assets/" + asset + "/" + version + "/description/v1",
                jpeg,
                Map.of()));
    return json.treeToValue(result, VisualLabels.class);
  }

  /** Xóa chỉ mục của ảnh. */
  public void delete(Post post) {
    UUID asset = post.asset();
    JsonNode result =
        send(
            new Call(
                post.getOwnerId(),
                "delete:" + asset,
                "DELETE",
                "/internal/assets/" + asset,
                null,
                null));
    requireStatus(result, "deleted");
  }

  /** Chấm một bình luận. Lỗi được trả về như một kết quả để bình luận không bị mất. */
  public ModerationResult predictComment(UUID owner, String text) {
    try {
      byte[] body = json.writeValueAsBytes(Map.of("text", text));
      return validatePrediction(
          send(new Call(owner, MODERATION, "POST", "/api/v1/moderation/predict", body, null)));
    } catch (RuntimeException unavailable) {
      return PredictionFailure.AI_UNAVAILABLE;
    }
  }

  /** Chỉ tin dự đoán khi đúng phiên bản mô hình, đủ xác suất và nhãn khớp xác suất cao nhất. */
  static ModerationResult validatePrediction(JsonNode result) {
    if (!MODERATION_MODEL.equals(result.path("model_version").asText(""))) {
      return PredictionFailure.MODEL_VERSION_MISMATCH;
    }
    JsonNode scores = result.path("probabilities");
    CommentDisplayLevel[] labels = CommentDisplayLevel.values();
    if (result.size() != 4
        || !scores.isObject()
        || scores.size() != labels.length
        || !result.path("truncated").isBoolean()) {
      return PredictionFailure.INVALID_PREDICTION;
    }
    double sum = 0;
    double confidence = -1;
    CommentDisplayLevel best = null;
    for (CommentDisplayLevel label : labels) {
      JsonNode score = scores.path(label.name());
      if (!score.isNumber()) {
        return PredictionFailure.INVALID_PREDICTION;
      }
      double value = score.asDouble();
      if (!Double.isFinite(value) || value < 0 || value > 1) {
        return PredictionFailure.INVALID_PREDICTION;
      }
      sum += value;
      if (value > confidence) {
        best = label;
        confidence = value;
      }
    }
    if (Math.abs(sum - 1) > 1e-6
        || best == null
        || !best.name().equals(result.path("label").asText())) {
      return PredictionFailure.INVALID_PREDICTION;
    }
    return new CommentPrediction(
        best,
        confidence,
        scores.path(CommentDisplayLevel.HATE.name()).asDouble(),
        result.path("truncated").asBoolean(),
        result.toString());
  }

  /**
   * Tạo "giấy phép" dạng JWT ký bằng HMAC-SHA256, chỉ dùng cho đúng người và đúng thao tác, có hạn
   * 45 giây. Nhờ vậy dù token chung bị lộ, kẻ xấu cũng không đọc được dữ liệu của người khác.
   */
  public String capability(UUID owner, String operation, String secret) {
    try {
      long now = Instant.now().getEpochSecond();
      String header = base64Url(json.writeValueAsBytes(Map.of("alg", "HS256", "typ", "JWT")));
      String claims =
          base64Url(
              json.writeValueAsBytes(
                  Map.of(
                      "sub", owner.toString(),
                      "op", operation,
                      "iat", now,
                      "exp", now + CAPABILITY_LIFETIME_SECONDS,
                      "iss", "post-service",
                      "aud", "loccoc-ai",
                      "jti", UUID.randomUUID().toString())));
      String unsigned = header + "." + claims;
      var mac = Mac.getInstance("HmacSHA256");
      mac.init(new SecretKeySpec(secret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
      return unsigned
          + "."
          + base64Url(mac.doFinal(unsigned.getBytes(StandardCharsets.US_ASCII)));
    } catch (Exception e) {
      throw unavailable();
    }
  }

  private JsonNode send(Call call) {
    boolean moderation = call.operation().equals(MODERATION);
    // Kiểm duyệt bình luận chạy độc lập, không phụ thuộc vào việc bật tìm kiếm ảnh.
    if (!moderation && !enabled()) {
      throw new Unavailable("SEMANTIC_DISABLED");
    }
    String token = serviceToken();
    String secret = actorSecret();
    if (token.length() < MIN_SECRET_LENGTH
        || secret.length() < MIN_SECRET_LENGTH
        || token.equals(secret)) {
      throw new Unavailable("SEMANTIC_CONFIGURATION_ERROR");
    }
    try {
      HttpRequest request = buildRequest(call, token, secret);
      HttpResponse<byte[]> response =
          moderation
              ? sendWithDeadline(request)
              : http.send(request, new BoundedBodyHandler(MAX_RESPONSE_BYTES));
      JsonNode body = json.readTree(response.body());
      if (response.statusCode() != 200) {
        String code = body.path("code").asText();
        throw new Unavailable(SAFE_REASONS.contains(code) ? code : UNAVAILABLE);
      }
      return body;
    } catch (Unavailable e) {
      throw e;
    } catch (InterruptedException e) {
      Thread.currentThread().interrupt();
      throw unavailable();
    } catch (Exception e) {
      throw unavailable();
    }
  }

  /**
   * Giới hạn tổng thời gian chờ, kể cả lúc đọc body (timeout của request chỉ tính tới khi nhận
   * header), vì người dùng đang đợi bình luận được gửi.
   */
  private HttpResponse<byte[]> sendWithDeadline(HttpRequest request) throws Exception {
    var response = http.sendAsync(request, new BoundedBodyHandler(MAX_RESPONSE_BYTES));
    try {
      return response.get(MODERATION_TIMEOUT.toSeconds(), TimeUnit.SECONDS);
    } finally {
      if (!response.isDone()) {
        response.cancel(true);
      }
    }
  }

  private HttpRequest buildRequest(Call call, String token, String secret) {
    boolean isImage = call.metadata() != null;
    var builder =
        HttpRequest.newBuilder(aiOrigin().resolve(call.path()))
            .timeout(timeoutFor(call.operation()))
            .header("x-service-token", token)
            .header("x-ai-actor", capability(call.owner(), call.operation(), secret))
            .header("Content-Type", isImage ? "image/jpeg" : "application/json");
    if (isImage) {
      builder.header("x-ai-metadata", base64Url(json.writeValueAsBytes(call.metadata())));
    }
    return builder
        .method(
            call.method(),
            call.body() == null
                ? HttpRequest.BodyPublishers.noBody()
                : HttpRequest.BodyPublishers.ofByteArray(call.body()))
        .build();
  }

  private static Duration timeoutFor(String operation) {
    if (operation.equals("search")) {
      return SEARCH_TIMEOUT;
    }
    if (operation.equals(MODERATION)) {
      return MODERATION_TIMEOUT;
    }
    return operation.startsWith("describe-v1:") ? DESCRIBE_TIMEOUT : ASSET_TIMEOUT;
  }

  /** Địa chỉ ai-service phải là origin thuần (scheme + host + port). */
  private URI aiOrigin() {
    URI origin = URI.create(env.getProperty("post.ai-url", "http://127.0.0.1:8087"));
    boolean valid =
        Set.of("http", "https").contains(origin.getScheme())
            && origin.getHost() != null
            && origin.getUserInfo() == null
            && origin.getQuery() == null
            && origin.getFragment() == null
            && (origin.getPath().isEmpty() || origin.getPath().equals("/"));
    if (!valid) {
      throw unavailable();
    }
    return origin;
  }

  private static List<Hit> parseHits(JsonNode items) {
    var hits = new ArrayList<Hit>();
    for (JsonNode item : items) {
      try {
        int version = item.path("assetVersion").asInt();
        if (version > 0) {
          UUID asset = UUID.fromString(item.path("assetId").asText());
          hits.add(new Hit(asset, version, parseScore(item.path("score"))));
        }
      } catch (IllegalArgumentException ignored) {
        // Một kết quả có id hỏng thì bỏ qua, không làm hỏng cả lượt tìm kiếm.
      }
    }
    return hits;
  }

  private static Double parseScore(JsonNode node) {
    return node.isNumber() && Double.isFinite(node.asDouble()) ? node.asDouble() : null;
  }

  private void requireSameProfile(JsonNode result) {
    if (!profile().equals(result.path("profileId").asText())) {
      throw unavailable();
    }
  }

  private static void requireStatus(JsonNode result, String expected) {
    if (!expected.equals(result.path("status").asText())) {
      throw unavailable();
    }
  }

  private int embeddingDim() {
    return env.getProperty("post.embedding-dim", Integer.class, DEFAULT_EMBEDDING_DIM);
  }

  private String serviceToken() {
    return env.getProperty("post.ai-token", "");
  }

  private String actorSecret() {
    return env.getProperty("post.ai-actor-secret", "");
  }

  private static String base64Url(byte[] bytes) {
    return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
  }

  private static IllegalStateException unavailable() {
    return new IllegalStateException(UNAVAILABLE);
  }
}
