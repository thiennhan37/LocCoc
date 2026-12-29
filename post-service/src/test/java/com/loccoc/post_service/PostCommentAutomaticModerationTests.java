package com.loccoc.post_service;

import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.service.FeedAudienceClient;
import com.loccoc.post_service.service.MomentAiClient;
import com.loccoc.post_service.service.MomentAiClient.CommentPrediction;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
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
    "spring.datasource.url=jdbc:h2:mem:auto-comments;MODE=PostgreSQL;DB_CLOSE_DELAY=-1",
    "spring.jpa.hibernate.ddl-auto=create-drop",
    "post.comment-manual-review-enabled=false"
})
@AutoConfigureMockMvc
class PostCommentAutomaticModerationTests {
  private static final String PATH = "/posts/{postId}/comments";
  @Autowired MockMvc mvc;
  @Autowired JdbcTemplate db;
  @MockitoBean FeedAudienceClient audience;
  @MockitoBean MomentAiClient ai;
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
    db.update("insert into moments(id,owner_id,media_key,media_type,created_at) values(?,?,?,0,?)",
        postId, owner, "/posts/media/" + postId, Timestamp.from(Instant.now()));
  }

  @Test void routesConfidentLabelsAndHidesUnknownEvenFromTheOwner() throws Exception {
    prediction("clean", CommentDisplayLevel.CLEAN, .99, false);
    prediction("offensive", CommentDisplayLevel.OFFENSIVE, .90, false);
    prediction("hate", CommentDisplayLevel.HATE, .95, false);
    prediction("borderline", CommentDisplayLevel.CLEAN, .989, false);
    prediction("cut", CommentDisplayLevel.CLEAN, .999, true);
    create(UUID.randomUUID(), "clean").andExpect(jsonPath("$.displayLevel").value("CLEAN"));
    create(UUID.randomUUID(), "offensive").andExpect(jsonPath("$.displayLevel").value("OFFENSIVE"));
    create(UUID.randomUUID(), "hate").andExpect(jsonPath("$.displayLevel").value("HATE"));
    assertUnknown("borderline", "LOW_CONFIDENCE");
    assertUnknown("cut", "TRUNCATED");
    assertUnknown("down", "AI_UNAVAILABLE");

    list("friend", "DEFAULT").andExpect(jsonPath("$.items.length()").value(1));
    list("friend", "EXPANDED").andExpect(jsonPath("$.items.length()").value(2));
    list("friend", "ALL").andExpect(status().isForbidden());
    list("owner", "ALL").andExpect(jsonPath("$.items.length()").value(3));
    list("author", "DEFAULT").andExpect(jsonPath("$.items.length()").value(4));
    mvc.perform(get("/internal/comment-reviews").header("Authorization", "Bearer admin"))
        .andExpect(status().isNotFound());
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
    assertUnknown("Ảnh hơi tối, mình chưa thích lắm", "LOW_CONFIDENCE");
    list("friend", "DEFAULT").andExpect(jsonPath("$.items.length()").value(1));
    list("owner", "ALL").andExpect(jsonPath("$.items.length()").value(1));
  }

  private void assertUnknown(String text, String reason) throws Exception {
    create(UUID.randomUUID(), text).andExpect(jsonPath("$.moderationStatus").value("UNKNOWN"))
        .andExpect(jsonPath("$.displayLevel").isEmpty());
    assertThat(db.queryForObject("select moderation_reason from post_comments where body=?", String.class, text))
        .isEqualTo(reason);
  }

  private void prediction(String text, CommentDisplayLevel level, double confidence, boolean truncated) {
    when(ai.predictComment(author, text)).thenReturn(new CommentPrediction(level, confidence, truncated, "{}"));
  }

  private ResultActions create(UUID request, String body) throws Exception {
    return mvc.perform(post(PATH, postId).header("Authorization", "Bearer author").contentType("application/json")
        .content(json.writeValueAsString(Map.of("requestId", request, "body", body))))
        .andExpect(status().isCreated());
  }

  private ResultActions list(String viewer, String mode) throws Exception {
    return mvc.perform(get(PATH, postId).header("Authorization", "Bearer " + viewer).param("view", mode));
  }
}
