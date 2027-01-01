package com.loccoc.post_service.service;
import com.loccoc.post_service.exception.*;
import java.net.URI;
import java.net.http.*;
import java.time.Duration;
import java.time.Instant;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import tools.jackson.databind.json.JsonMapper;
/** Delegate cryptographic JWT and current account/session checks to IAM, like the feed. */
@Component
public class UserIdentityClient {
  private static final Map<String,Integer> SMART_SEARCH_TIER_PRIORITIES = Map.of(
      "FREE",0,"PRO",1,"VIP",2,"ENTERPRISE",3);
  public record SearchIdentity(UUID userId,String tierCode,Instant tierExpiresAt) {
    public boolean canUseSmartSearch(Instant now) {
      return tierCode!=null && tierExpiresAt!=null && tierExpiresAt.isAfter(now)
          && SMART_SEARCH_TIER_PRIORITIES.getOrDefault(tierCode.trim().toUpperCase(Locale.ROOT),-1)>=1;
    }
  }
  private final URI endpoint;
  private final HttpClient http=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).followRedirects(HttpClient.Redirect.NEVER).build();
  public UserIdentityClient(@Value("${post.user-service-url:http://127.0.0.1:8081}") String url) {
    endpoint=URI.create(url.replaceAll("/+$","")+"/users/me");
  }
  public UUID resolve(String authorization) {
    try { return UUID.fromString(profile(authorization).path("id").asText()); }
    catch(AppException e) { throw e; }
    catch(Exception e) { throw new AppException(ErrorCode.SERVICE_UNAVAILABLE); }
  }
  public SearchIdentity resolveSearchIdentity(String authorization) {
    var profile=profile(authorization);
    try {
      String tierCode=profile.path("currentTierCode").isTextual()?profile.path("currentTierCode").asText():null;
      String expires=profile.path("currentTierExpiresAt").isTextual()?profile.path("currentTierExpiresAt").asText():null;
      return new SearchIdentity(
          UUID.fromString(profile.path("id").asText()),
          tierCode,
          expires==null?null:Instant.parse(expires));
    }
    catch(Exception e) { throw new AppException(ErrorCode.SERVICE_UNAVAILABLE); }
  }
  private tools.jackson.databind.JsonNode profile(String authorization) {
    if(authorization==null || authorization.length()>16384 || !authorization.matches("(?i)Bearer [^\\s,]+")) throw new AppException(ErrorCode.UNAUTHENTICATED);
    try {
      var request=HttpRequest.newBuilder(endpoint).timeout(Duration.ofSeconds(5)).header("Authorization",authorization).GET().build();
      var response=http.send(request,HttpResponse.BodyHandlers.ofString());
      if(response.statusCode()==401 || response.statusCode()==404) throw new AppException(ErrorCode.UNAUTHENTICATED);
      if(response.statusCode()==403) throw new AppException(ErrorCode.ACCESS_DENIED);
      if(response.statusCode()!=200 || response.body().length()>65536) throw new AppException(ErrorCode.SERVICE_UNAVAILABLE);
      return JsonMapper.builder().build().readTree(response.body());
    } catch(AppException e) { throw e; }
    catch(InterruptedException e) { Thread.currentThread().interrupt(); throw new AppException(ErrorCode.SERVICE_UNAVAILABLE); }
    catch(Exception e) { throw new AppException(ErrorCode.SERVICE_UNAVAILABLE); }
  }
}
