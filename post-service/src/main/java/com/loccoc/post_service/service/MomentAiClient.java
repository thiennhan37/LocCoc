package com.loccoc.post_service.service;
import com.loccoc.post_service.dto.MomentSearch;
import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.entity.Post;
import java.net.*;
import java.net.http.*;
import java.nio.charset.StandardCharsets;
import java.time.*;
import java.util.*;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.springframework.core.env.Environment;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;
@Component
public class MomentAiClient {
  private static final org.slf4j.Logger LOG=org.slf4j.LoggerFactory.getLogger(MomentAiClient.class);
  public static class Unavailable extends IllegalStateException {
    private final String reason;
    public Unavailable(String reason) { super(reason);this.reason=reason; }
    public String reason() { return reason; }
  }
  public record Hit(UUID assetId,int assetVersion,Double score) {
    public Hit(UUID id,int version) { this(id,version,null); }
  }
  private static final Set<String> SAFE_REASONS=Set.of("SEMANTIC_DISABLED","SEMANTIC_UNAVAILABLE","SEMANTIC_CONFIGURATION_ERROR","QUERY_TRANSLATION_UNAVAILABLE","QUERY_TRANSLATION_CONFIGURATION_ERROR","PROVIDER_QUOTA_EXHAUSTED","PROVIDER_RATE_LIMITED","PROVIDER_TIMEOUT","PROVIDER_UNAVAILABLE","PROVIDER_CONFIGURATION_ERROR","QUOTA_UNAVAILABLE","OWNER_RATE_LIMITED","INDEX_UNAVAILABLE","INDEX_SCHEMA_MISMATCH");
  private final Environment env;
  private final JsonMapper json=JsonMapper.builder().build();
  private final HttpClient http=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).followRedirects(HttpClient.Redirect.NEVER).build();
  public MomentAiClient(Environment env) {
    this.env=env;
    if(!Set.of(768,1536,3072).contains(env.getProperty("post.embedding-dim",Integer.class,768))) throw new IllegalArgumentException("Unsupported embedding dimension");
    LOG.info("Semantic search enabled={} profile={} credentialsConfigured={}",enabled(),profile(),env.getProperty("post.ai-token","").length()>=32 && env.getProperty("post.ai-actor-secret","").length()>=32);
  }
  public String profile() { return "gemini2-d"+env.getProperty("post.embedding-dim",Integer.class,768)+"-imgv1-queryv1"; }
  public boolean enabled() { return env.getProperty("post.semantic-enabled",Boolean.class,false); }
  public String capability(UUID owner,String operation,String secret) {
    try {
      long now=Instant.now().getEpochSecond();
      String head=encode(json.writeValueAsBytes(Map.of("alg","HS256","typ","JWT")));
      String body=encode(json.writeValueAsBytes(Map.of("sub",owner.toString(),"op",operation,"iat",now,"exp",now+45,"iss","post-service","aud","loccoc-ai","jti",UUID.randomUUID().toString())));
      var mac=Mac.getInstance("HmacSHA256");mac.init(new SecretKeySpec(secret.getBytes(StandardCharsets.UTF_8),"HmacSHA256"));
      return head+"."+body+"."+encode(mac.doFinal((head+"."+body).getBytes(StandardCharsets.US_ASCII)));
    } catch(Exception e) { throw unavailable(); }
  }
  private String encode(byte[] bytes) { return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes); }
  private JsonNode call(UUID owner,String op,String method,String path,byte[] body,Map<String,Object> metadata) {
    if(!op.equals("moderation") && !enabled()) throw new Unavailable("SEMANTIC_DISABLED");
    String token=env.getProperty("post.ai-token",""),secret=env.getProperty("post.ai-actor-secret","");
    if(token.length()<32 || secret.length()<32 || token.equals(secret)) throw new Unavailable("SEMANTIC_CONFIGURATION_ERROR");
    try {
      URI origin=URI.create(env.getProperty("post.ai-url","http://127.0.0.1:8087"));
      if(!Set.of("http","https").contains(origin.getScheme()) || origin.getHost()==null || origin.getUserInfo()!=null || origin.getQuery()!=null || origin.getFragment()!=null || !(origin.getPath().isEmpty() || origin.getPath().equals("/"))) throw unavailable();
      var builder=HttpRequest.newBuilder(origin.resolve(path)).timeout(Duration.ofSeconds(op.startsWith("describe-v1:")?25:op.equals("moderation")?3:op.equals("search")?10:12))
        .header("x-service-token",token).header("x-ai-actor",capability(owner,op,secret))
        .header("Content-Type",metadata==null?"application/json":"image/jpeg");
      if(metadata!=null) builder.header("x-ai-metadata",encode(json.writeValueAsBytes(metadata)));
      var request = builder.method(method,body==null?HttpRequest.BodyPublishers.noBody():HttpRequest.BodyPublishers.ofByteArray(body)).build();
      var response = op.equals("moderation") ? sendModeration(request) : http.send(request, boundedBody());
      if(response.body().length>128*1024) throw unavailable();
      if(response.statusCode()!=200) {
        String code=json.readTree(response.body()).path("code").asText();
        throw new Unavailable(SAFE_REASONS.contains(code)?code:"SEMANTIC_UNAVAILABLE");
      }
      return json.readTree(response.body());
    } catch(Unavailable e) { throw e; }
    catch(InterruptedException e) { Thread.currentThread().interrupt();throw unavailable(); }
    catch(Exception e) { throw unavailable(); }
  }
  private HttpResponse<byte[]> sendModeration(HttpRequest request) throws Exception {
    var response = http.sendAsync(request, boundedBody());
    try {
      return response.get(3, java.util.concurrent.TimeUnit.SECONDS);
    } finally {
      if (!response.isDone()) response.cancel(true);
    }
  }

  private static final String MODERATION_MODEL = "loccoc-hsd-v1.2@visobert-v12-colab-10e-01-epoch-02";
  public sealed interface ModerationResult permits CommentPrediction, PredictionFailure {}
  public enum PredictionFailure implements ModerationResult {
    AI_UNAVAILABLE, MODEL_VERSION_MISMATCH, INVALID_PREDICTION
  }
  public record CommentPrediction(CommentDisplayLevel label, double confidence, double hateScore, boolean truncated, String json)
      implements ModerationResult {}

  public ModerationResult predictComment(UUID owner, String text) {
    try {
      var result = call(owner, "moderation", "POST", "/api/v1/moderation/predict",
          json.writeValueAsBytes(Map.of("text", text)), null);
      return validatePrediction(result);
    } catch (RuntimeException unavailable) {
      return PredictionFailure.AI_UNAVAILABLE;
    }
  }

  static ModerationResult validatePrediction(JsonNode result) {
    if (!MODERATION_MODEL.equals(result.path("model_version").asText("")))
      return PredictionFailure.MODEL_VERSION_MISMATCH;
    var scores = result.path("probabilities");
    var labels = CommentDisplayLevel.values();
    if (result.size() != 4 || !scores.isObject() || scores.size() != labels.length
        || !result.path("truncated").isBoolean()) return PredictionFailure.INVALID_PREDICTION;
    double sum = 0;
    double confidence = -1;
    CommentDisplayLevel best = null;
    for (var label : labels) {
      var score = scores.path(label.name());
      if (!score.isNumber()) return PredictionFailure.INVALID_PREDICTION;
      double value = score.asDouble();
      if (!Double.isFinite(value) || value < 0 || value > 1) return PredictionFailure.INVALID_PREDICTION;
      sum += value;
      if (value > confidence) {
        best = label;
        confidence = value;
      }
    }
    if (Math.abs(sum - 1) > 1e-6 || best == null || !best.name().equals(result.path("label").asText()))
      return PredictionFailure.INVALID_PREDICTION;
    return new CommentPrediction(best, confidence, scores.path("HATE").asDouble(),
        result.path("truncated").asBoolean(), result.toString());
  }

  public List<Hit> search(UUID owner,MomentSearch query) {
    var body=new HashMap<String,Object>();body.put("query",query.query().isBlank()?"ảnh":query.query());body.put("limit",200);
    body.put("album_id",query.albumId());body.put("place",query.place());body.put("date_from",query.dateFrom());body.put("date_to",query.dateTo());
    var result=call(owner,"search","POST","/internal/search",json.writeValueAsBytes(body),null);
    if(!profile().equals(result.path("profileId").asText()) || !result.path("items").isArray() || result.path("items").size()>200) throw unavailable();
    var hits=new ArrayList<Hit>();
    for(var item:result.path("items")) {
      try {
        int version=item.path("assetVersion").asInt();
        var node=item.path("score");
        Double score=node.isNumber() && Double.isFinite(node.asDouble())?node.asDouble():null;
        if(version>0) hits.add(new Hit(UUID.fromString(item.path("assetId").asText()),version,score));
      }
      catch(IllegalArgumentException ignored) { }
    }
    return hits;
  }
  public void index(Post post,byte[] jpeg) {
    var metadata=new HashMap<String,Object>();metadata.put("capturedAt",post.captured().toString());metadata.put("albumId",post.getAlbumId());metadata.put("place",post.getPlace());
    String asset=post.asset().toString();
    var result=call(post.getOwnerId(),"index:"+asset+":"+post.getAssetVersion(),"PUT","/internal/assets/"+asset+"/"+post.getAssetVersion(),jpeg,metadata);
    if(!profile().equals(result.path("profileId").asText()) || !"ready".equals(result.path("status").asText())) throw unavailable();
  }
  public VisualLabels describe(Post post,byte[] jpeg) {
    String asset=post.asset().toString();
    var result=call(post.getOwnerId(),"describe-v1:"+asset+":"+post.getAssetVersion(),"PUT",
      "/internal/assets/"+asset+"/"+post.getAssetVersion()+"/description/v1",jpeg,Map.of());
    return json.treeToValue(result,VisualLabels.class);
  }
  public void delete(Post post) {
    var result=call(post.getOwnerId(),"delete:"+post.asset(),"DELETE","/internal/assets/"+post.asset(),null,null);
    if(!"deleted".equals(result.path("status").asText())) throw unavailable();
  }
  private HttpResponse.BodyHandler<byte[]> boundedBody() {
    return info -> new HttpResponse.BodySubscriber<byte[]>() {
      private final HttpResponse.BodySubscriber<byte[]> body=HttpResponse.BodySubscribers.ofByteArray();
      private java.util.concurrent.Flow.Subscription subscription;
      private long size;
      private boolean ended;
      public java.util.concurrent.CompletionStage<byte[]> getBody() { return body.getBody(); }
      public void onSubscribe(java.util.concurrent.Flow.Subscription value) { subscription=value;body.onSubscribe(value); }
      public void onNext(List<java.nio.ByteBuffer> chunks) {
        if(ended) return;
        for(var chunk:chunks) size+=chunk.remaining();
        if(size>128*1024) { ended=true;subscription.cancel();body.onError(new java.io.IOException("AI response too large"));return; }
        body.onNext(chunks);
      }
      public void onError(Throwable error) { if(!ended) { ended=true;body.onError(error); } }
      public void onComplete() { if(!ended) { ended=true;body.onComplete(); } }
    };
  }
  private IllegalStateException unavailable() { return new IllegalStateException("SEMANTIC_UNAVAILABLE"); }
}
