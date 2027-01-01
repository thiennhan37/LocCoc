package com.loccoc.post_service;

import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.service.FeedAudienceClient;
import com.loccoc.post_service.service.CommentReviewerAccess;
import com.loccoc.post_service.service.MomentAiClient;
import com.loccoc.post_service.service.MomentAiClient.CommentPrediction;
import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import tools.jackson.databind.json.JsonMapper;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties = {
    "spring.datasource.url=${COMMENT_TEST_DB_URL:jdbc:h2:mem:auto-comments;MODE=PostgreSQL;DB_CLOSE_DELAY=-1}",
    "spring.datasource.username=${COMMENT_TEST_DB_USER:sa}",
    "spring.datasource.password=${COMMENT_TEST_DB_PASSWORD:}",
    "spring.jpa.hibernate.ddl-auto=${COMMENT_TEST_DB_DDL:create-drop}",
    "post.comment-manual-review-enabled=false"
})
@AutoConfigureMockMvc
class PostCommentAutomaticModerationTests {
  private static final String PATH = "/posts/{postId}/comments";
  @Autowired MockMvc mvc;
  @Autowired JdbcTemplate db;
  @MockitoBean FeedAudienceClient audience;
  @MockitoBean MomentAiClient ai;
  @MockitoBean CommentReviewerAccess reviewer;
  private final JsonMapper json = JsonMapper.builder().build();
  private final UUID owner = UUID.randomUUID();
  private final UUID author = UUID.randomUUID();
  private final UUID friend = UUID.randomUUID();
  private final UUID postId = UUID.randomUUID();

  @BeforeEach void setUp() {
    var members = Map.of(owner, new FeedAudienceClient.Author(owner, "owner", "Owner"),
        author, new FeedAudienceClient.Author(author, "author", "Author"),
        friend, new FeedAudienceClient.Author(friend, "friend", "Friend"));
    when(audience.resolve("Bearer owner")).thenReturn(new FeedAudienceClient.Audience(owner, members));
    when(audience.resolve("Bearer author")).thenReturn(new FeedAudienceClient.Audience(author, members));
    when(audience.resolve("Bearer friend")).thenReturn(new FeedAudienceClient.Audience(friend, members));
    when(reviewer.requireAdmin("Bearer admin")).thenReturn(owner);
    db.update("insert into moments(id,owner_id,media_key,media_type,created_at) values(?,?,?,0,?)",
        postId, owner, "/posts/media/" + postId, Timestamp.from(Instant.now()));
  }

  @AfterEach void clearReviewFixtures() {
    db.update("delete from comment_reviews where comment_id in (select id from post_comments where post_id=?)", postId);
    db.update("delete from comment_review_requests where comment_id in (select id from post_comments where post_id=?)", postId);
  }

  @Test void routesConfidentLabelsAndHidesUnknownEvenFromTheOwner() throws Exception {
    prediction("clean", CommentDisplayLevel.CLEAN, .80, false);
    prediction("offensive", CommentDisplayLevel.OFFENSIVE, .72, false);
    prediction("hate", CommentDisplayLevel.HATE, .78, false);
    prediction("borderline", CommentDisplayLevel.CLEAN, .79, false);
    prediction("cut", CommentDisplayLevel.CLEAN, .999, true);
    create(UUID.randomUUID(), "clean").andExpect(jsonPath("$.displayLevel").value("CLEAN"));
    var warning = id(create(UUID.randomUUID(), "offensive").andExpect(jsonPath("$.moderationAction").value("CONFIRM")));
    var blocked = id(create(UUID.randomUUID(), "hate").andExpect(jsonPath("$.moderationAction").value("BLOCKED")));
    assertUnknown("borderline", "LOW_CONFIDENCE");
    assertUnknown("cut", "TRUNCATED");
    assertUnknown("down", "AI_UNAVAILABLE");

    list("friend", "DEFAULT").andExpect(jsonPath("$.items.length()").value(1));
    list("friend", "EXPANDED").andExpect(jsonPath("$.items.length()").value(1));
    list("friend", "ALL").andExpect(status().isForbidden());
    list("owner", "ALL").andExpect(jsonPath("$.items.length()").value(1))
        .andExpect(jsonPath("$.commentCount").value(1));
    list("author", "DEFAULT").andExpect(jsonPath("$.items.length()").value(6));
    moderate("author", blocked, 1, "CONFIRM").andExpect(status().isConflict());
    moderate("owner", warning, 1, "CONFIRM").andExpect(status().isNotFound());
    moderate("author", warning, 1, "CONFIRM").andExpect(status().isOk())
        .andExpect(jsonPath("$.displayLevel").value("OFFENSIVE"));
    moderate("author", warning, 1, "CONFIRM").andExpect(status().isOk())
        .andExpect(jsonPath("$.id").value(warning.toString()));
    list("friend", "DEFAULT").andExpect(jsonPath("$.items.length()").value(1));
    list("friend", "EXPANDED").andExpect(jsonPath("$.items.length()").value(2))
        .andExpect(jsonPath("$.commentCount").value(2));
    reviewQueue().andExpect(jsonPath("$").isEmpty());
  }

  @Test void requestsKeepTheirVersionAndNeverPublishAnEdit() throws Exception {
    prediction("blocked", CommentDisplayLevel.HATE, .90, false);
    prediction("edit", CommentDisplayLevel.HATE, .91, false);
    var id = id(create(UUID.randomUUID(), "blocked"));
    moderate("friend", id, 1, "REQUEST_REVIEW").andExpect(status().isNotFound());
    moderate("author", id, 1, "REQUEST_REVIEW").andExpect(status().isOk())
        .andExpect(jsonPath("$.reviewRequested").value(true));
    moderate("author", id, 1, "REQUEST_REVIEW").andExpect(status().isOk());
    mvc.perform(patch(PATH + "/{id}", postId, id).header("Authorization", "Bearer author")
        .contentType("application/json").content("{\"body\":\"edit\"}"))
        .andExpect(status().isOk()).andExpect(jsonPath("$.contentVersion").value(2))
        .andExpect(jsonPath("$.reviewRequested").value(false));
    moderate("author", id, 1, "CONFIRM").andExpect(status().isConflict());
    moderate("author", id, 1, "REQUEST_REVIEW").andExpect(status().isConflict());
    reviewQueue().andExpect(jsonPath("$.length()").value(1))
        .andExpect(jsonPath("$[0].body").value("blocked")).andExpect(jsonPath("$[0].version").value(1));
    review(id, 1, "APPROVED", "CLEAN").andExpect(status().isNoContent());
    review(id, 1, "APPROVED", "CLEAN").andExpect(status().isConflict());
    list("owner", "ALL").andExpect(jsonPath("$.items").isEmpty());
    list("author", "DEFAULT").andExpect(jsonPath("$.items[0].moderationAction").value("BLOCKED"));
    moderate("author", id, 2, "REQUEST_REVIEW").andExpect(status().isOk());
    review(id, 2, "APPROVED", "HATE").andExpect(status().isBadRequest());
    review(id, 2, "APPROVED", "CLEAN").andExpect(status().isNoContent());
    list("owner", "ALL").andExpect(jsonPath("$.items").isEmpty()).andExpect(jsonPath("$.commentCount").value(0));
    list("author", "DEFAULT").andExpect(jsonPath("$.items[0].moderationAction").value("PUBLISH"));
    moderate("author", id, 2, "CONFIRM").andExpect(status().isOk())
        .andExpect(jsonPath("$.displayLevel").value("CLEAN"));
    list("friend", "DEFAULT").andExpect(jsonPath("$.items[0].body").value("edit"))
        .andExpect(jsonPath("$.commentCount").value(1));
    reviewQueue().andExpect(jsonPath("$").isEmpty());
  }

  @Test void handlesUncertaintyTruncationAndTechnicalRetry() throws Exception {
    when(ai.predictComment(author, "low")).thenReturn(
        new CommentPrediction(CommentDisplayLevel.CLEAN, .75, .0999, false, "{}"));
    when(ai.predictComment(author, "edge")).thenReturn(
        new CommentPrediction(CommentDisplayLevel.CLEAN, .75, .10, false, "{}"));
    prediction("long", CommentDisplayLevel.CLEAN, .99, true);
    var low = id(create(UUID.randomUUID(), "low").andExpect(jsonPath("$.moderationAction").value("UNCERTAIN_CONFIRM")));
    var edge = id(create(UUID.randomUUID(), "edge").andExpect(jsonPath("$.moderationAction").value("UNCERTAIN_BLOCKED")));
    var cut = id(create(UUID.randomUUID(), "long").andExpect(jsonPath("$.moderationAction").value("SHORTEN")));
    var down = id(create(UUID.randomUUID(), "down").andExpect(jsonPath("$.moderationAction").value("RETRY")));
    moderate("author", edge, 1, "CONFIRM").andExpect(status().isConflict());
    moderate("author", cut, 1, "CONFIRM").andExpect(status().isConflict());
    moderate("author", down, 1, "REQUEST_REVIEW").andExpect(status().isConflict());
    moderate("author", low, 1, "CONFIRM").andExpect(status().isOk())
        .andExpect(jsonPath("$.displayLevel").value("OFFENSIVE"));
    prediction("down", CommentDisplayLevel.CLEAN, .85, false);
    moderate("author", down, 1, "RETRY").andExpect(status().isOk())
        .andExpect(jsonPath("$.displayLevel").value("CLEAN"));
  }

  @Test void editsReevaluateAndRequestRetriesDoNotRepeatInference() throws Exception {
    prediction("clean", CommentDisplayLevel.CLEAN, .999, false);
    UUID request = UUID.randomUUID();
    var response = create(request, "clean").andReturn().getResponse();
    UUID id = UUID.fromString(json.readTree(response.getContentAsString()).path("id").asText());
    create(request, "clean").andExpect(jsonPath("$.id").value(id.toString()));
    verify(ai).predictComment(author, "clean");

    mvc.perform(patch(PATH + "/{id}", postId, id).header("Authorization", "Bearer author")
        .contentType("application/json").content("{\"body\":\"changed\"}"))
        .andExpect(status().isOk()).andExpect(jsonPath("$.moderationStatus").value("UNKNOWN"));
    list("owner", "ALL").andExpect(jsonPath("$.items").isEmpty());
    list("author", "DEFAULT").andExpect(jsonPath("$.items[0].body").value("changed"));
    assertThat(db.queryForObject("select display_level from post_comments where id=?", String.class, id)).isNull();
  }

  @Test void rejectsAnOtherwiseConfidentPredictionFromAnotherModel() throws Exception {
    var server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
    server.createContext("/api/v1/moderation/predict", exchange -> {
      try (exchange) {
        exchange.getRequestBody().readAllBytes();
        byte[] response = """
            {"label":"CLEAN","probabilities":{"CLEAN":1,"OFFENSIVE":0,"HATE":0},
             "truncated":false,"model_version":"loccoc-hsd-v1.0@visobert-local-10e-01-epoch-07"}
            """.getBytes(StandardCharsets.UTF_8);
        exchange.sendResponseHeaders(200, response.length);
        exchange.getResponseBody().write(response);
      }
    });
    server.start();
    try {
      var client = new MomentAiClient(new org.springframework.mock.env.MockEnvironment()
          .withProperty("post.ai-token", UUID.randomUUID().toString())
          .withProperty("post.ai-actor-secret", UUID.randomUUID().toString())
          .withProperty("post.ai-url", "http://127.0.0.1:" + server.getAddress().getPort()));
      when(ai.predictComment(author, "mismatch")).thenAnswer(call -> client.predictComment(author, "mismatch"));
      assertUnknown("mismatch", "MODEL_VERSION_MISMATCH");
      assertThat(db.queryForObject("select prediction from post_comments where post_id=?", String.class, postId))
          .isNull();
      list("owner", "ALL").andExpect(jsonPath("$.items").isEmpty());
      list("friend", "EXPANDED").andExpect(jsonPath("$.items").isEmpty());
    } finally {
      server.stop(0);
    }
  }

  @Test void retryDoesNotReclassifyHistoricalDecisions() throws Exception {
    prediction("old", CommentDisplayLevel.CLEAN, .999, false);
    UUID request = UUID.randomUUID();
    create(request, "old");
    db.update("update post_comments set moderation_policy='auto-v2' where request_id=?", request);
    create(request, "old").andExpect(jsonPath("$.displayLevel").value("CLEAN"));
    verify(ai).predictComment(author, "old");
    assertThat(db.queryForObject("select moderation_policy from post_comments where request_id=?", String.class, request))
        .isEqualTo("auto-v2");

    UUID id = db.queryForObject("select id from post_comments where request_id=?", UUID.class, request);
    prediction("edited", CommentDisplayLevel.CLEAN, .80, false);
    mvc.perform(patch(PATH + "/{id}", postId, id).header("Authorization", "Bearer author")
        .contentType("application/json").content("{\"body\":\"edited\"}"))
        .andExpect(status().isOk()).andExpect(jsonPath("$.displayLevel").value("CLEAN"));
    assertThat(db.queryForObject("select moderation_policy from post_comments where id=?", String.class, id))
        .isEqualTo("auto-v4");
  }

  @Test void latePredictionCannotOverwriteAnEditOrExposePendingText() throws Exception {
    var waiting = new CountDownLatch(1);
    var resume = new CountDownLatch(1);
    when(ai.predictComment(author, "first")).thenAnswer(call -> {
      waiting.countDown();
      assertThat(resume.await(15, TimeUnit.SECONDS)).isTrue();
      return new CommentPrediction(CommentDisplayLevel.CLEAN, .999, .001, false, "{\"label\":\"CLEAN\"}");
    });
    when(ai.predictComment(author, "second")).thenReturn(
        new CommentPrediction(CommentDisplayLevel.HATE, .99, .99, false, "{\"label\":\"HATE\"}"));

    var request = UUID.randomUUID();
    try (var executor = Executors.newSingleThreadExecutor()) {
      var first = executor.submit(() -> create(request, "first"));
      try {
        assertThat(waiting.await(10, TimeUnit.SECONDS)).isTrue();
        list("owner", "ALL").andExpect(jsonPath("$.items").isEmpty());
        var pending = create(request, "first").andExpect(jsonPath("$.moderationStatus").value("UNKNOWN"))
            .andExpect(jsonPath("$.contentVersion").value(1)).andReturn().getResponse();
        var id = json.readTree(pending.getContentAsString()).path("id").asText();
        assertThat(db.queryForObject("select moderation_reason from post_comments where request_id=?",
            String.class, request)).isEqualTo("AI_PENDING");
        mvc.perform(patch(PATH + "/{id}", postId, id).header("Authorization", "Bearer author")
            .contentType("application/json").content("{\"body\":\"second\"}"))
            .andExpect(status().isOk()).andExpect(jsonPath("$.contentVersion").value(2))
            .andExpect(jsonPath("$.moderationAction").value("BLOCKED"));
      } finally {
        resume.countDown();
      }
      first.get(10, TimeUnit.SECONDS);
    }
    verify(ai).predictComment(author, "first");
    assertThat(db.queryForObject("select prediction from post_comments where request_id=?", String.class, request))
        .isEqualTo("{\"label\":\"HATE\"}");
    list("owner", "ALL").andExpect(jsonPath("$.items").isEmpty());
    list("author", "DEFAULT").andExpect(jsonPath("$.items.length()").value(1))
        .andExpect(jsonPath("$.items[0].contentVersion").value(2))
        .andExpect(jsonPath("$.items[0].moderationAction").value("BLOCKED"));
    list("friend", "EXPANDED").andExpect(jsonPath("$.items").isEmpty());
  }

  @Test
  @org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable(named="TEST_LIVE_MODERATION", matches="true")
  void appliesThresholdToPredictionsFromTheActualCheckpoint() throws Exception {
    var environment = new org.springframework.mock.env.MockEnvironment()
        .withProperty("post.ai-token", System.getenv("AI_SERVICE_TOKEN"))
        .withProperty("post.ai-actor-secret", System.getenv("AI_ACTOR_SECRET"))
        .withProperty("post.ai-url", System.getenv("POST_AI_SERVICE_URL"));
    var live = new MomentAiClient(environment);
    when(ai.predictComment(org.mockito.ArgumentMatchers.eq(author), org.mockito.ArgumentMatchers.anyString()))
        .thenAnswer(call -> live.predictComment(author, call.getArgument(1)));
    create(UUID.randomUUID(), "Ảnh đẹp quá").andExpect(jsonPath("$.displayLevel").value("CLEAN"));
    var warning = id(create(UUID.randomUUID(), "Ảnh xấu vãi").andExpect(jsonPath("$.moderationAction").value("CONFIRM")));
    moderate("author", warning, 1, "CONFIRM").andExpect(status().isOk());
    var blocked = id(create(UUID.randomUUID(), "Đồ ngu!").andExpect(jsonPath("$.moderationAction").value("BLOCKED")));
    moderate("author", blocked, 1, "REQUEST_REVIEW").andExpect(status().isOk());
    reviewQueue().andExpect(jsonPath("$[0].body").value("Đồ ngu!"));
    review(blocked, 1, "REJECTED", "HATE").andExpect(status().isNoContent());
    moderate("author", blocked, 1, "CONFIRM").andExpect(status().isConflict());
    create(UUID.randomUUID(), "Ảnh xấu quá").andExpect(jsonPath("$.moderationStatus").value("UNKNOWN"));
    create(UUID.randomUUID(), "Chán chết").andExpect(jsonPath("$.displayLevel").value("CLEAN"));
    create(UUID.randomUUID(), "Mày là đồ ngu").andExpect(jsonPath("$.moderationAction").value("BLOCKED"));
    assertUnknown("hay ".repeat(200).strip(), "TRUNCATED");
    var predictions = db.queryForList("select prediction from post_comments where post_id=? and moderation_policy='auto-v4'",
        String.class, postId);
    assertThat(predictions).hasSize(7).allSatisfy(value ->
        assertThat(json.readTree(value).path("model_version").asText())
            .isEqualTo("loccoc-hsd-v1.2@visobert-v12-colab-10e-01-epoch-02"));
    list("friend", "DEFAULT").andExpect(jsonPath("$.items.length()").value(2));
    list("friend", "EXPANDED").andExpect(jsonPath("$.items.length()").value(3));
    list("friend", "ALL").andExpect(status().isForbidden());
    list("owner", "ALL").andExpect(jsonPath("$.items.length()").value(3));
  }

  private void assertUnknown(String text, String reason) throws Exception {
    create(UUID.randomUUID(), text).andExpect(jsonPath("$.moderationStatus").value("UNKNOWN"))
        .andExpect(jsonPath("$.displayLevel").isEmpty());
    assertThat(db.queryForObject("select moderation_reason from post_comments where post_id=? and body=?", String.class, postId, text))
        .isEqualTo(reason);
  }

  private void prediction(String text, CommentDisplayLevel level, double confidence, boolean truncated) {
    when(ai.predictComment(author, text)).thenReturn(new CommentPrediction(level, confidence, .12, truncated, "{}"));
  }

  private ResultActions create(UUID request, String body) throws Exception {
    return mvc.perform(post(PATH, postId).header("Authorization", "Bearer author").contentType("application/json")
        .content(json.writeValueAsString(Map.of("requestId", request, "body", body))))
        .andExpect(status().isCreated());
  }

  private ResultActions list(String viewer, String mode) throws Exception {
    return mvc.perform(get(PATH, postId).header("Authorization", "Bearer " + viewer).param("view", mode));
  }

  private UUID id(ResultActions response) throws Exception {
    return UUID.fromString(json.readTree(response.andReturn().getResponse().getContentAsString()).path("id").asText());
  }

  private ResultActions moderate(String viewer, UUID id, int version, String action) throws Exception {
    return mvc.perform(put(PATH + "/{id}/moderation", postId, id).header("Authorization", "Bearer " + viewer)
        .contentType("application/json").content(json.writeValueAsString(Map.of("contentVersion", version, "action", action))));
  }

  private ResultActions reviewQueue() throws Exception {
    return mvc.perform(get("/internal/comment-reviews").header("Authorization", "Bearer admin")).andExpect(status().isOk());
  }

  private ResultActions review(UUID id, int version, String status, String level) throws Exception {
    return mvc.perform(post("/internal/comment-reviews/{postId}/{id}", postId, id)
        .header("Authorization", "Bearer admin").contentType("application/json")
        .content(json.writeValueAsString(Map.of("version", version, "status", status, "displayLevel", level))));
  }
}
