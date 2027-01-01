package com.loccoc.post_service;

import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.service.FeedAudienceClient;
import com.loccoc.post_service.service.PostAccounts;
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
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties = {
    "spring.datasource.url=jdbc:h2:mem:comments;MODE=PostgreSQL;DB_CLOSE_DELAY=-1",
    "spring.jpa.hibernate.ddl-auto=create-drop",
    "post.comment-manual-review-enabled=true"
})
@AutoConfigureMockMvc
class PostCommentApiTests {
  private static final String COMMENTS = "/posts/{postId}/comments";
  private static final String COMMENT = COMMENTS + "/{commentId}";
  @Autowired MockMvc mvc;
  @Autowired JdbcTemplate db;
  @Autowired PostAccounts accounts;
  @MockitoBean FeedAudienceClient audience;
  @MockitoBean com.loccoc.post_service.service.CommentReviewerAccess reviewers;
  @MockitoBean com.loccoc.post_service.service.MomentAiClient ai;
  private final UUID admin = UUID.randomUUID();
  private final JsonMapper json = JsonMapper.builder().build();
  private final UUID owner = UUID.randomUUID();
  private final UUID friend = UUID.randomUUID();
  private final UUID stranger = UUID.randomUUID();
  private final UUID postId = UUID.randomUUID();

  @BeforeEach void setUp() {
    when(reviewers.requireAdmin("Bearer admin")).thenReturn(admin);
    when(reviewers.requireAdmin("Bearer friend")).thenThrow(new AppException(ErrorCode.ACCESS_DENIED));
    var ownerProfile = new FeedAudienceClient.Author(owner, "owner", "Chủ bài");
    var friendProfile = new FeedAudienceClient.Author(friend, "friend", "Bạn bè");
    var authors = Map.of(owner, ownerProfile, friend, friendProfile);
    when(audience.resolve(null)).thenThrow(new AppException(ErrorCode.UNAUTHENTICATED));
    when(audience.resolve("Bearer owner")).thenReturn(new FeedAudienceClient.Audience(owner, authors));
    when(audience.resolve("Bearer friend")).thenReturn(new FeedAudienceClient.Audience(friend, authors));
    when(audience.resolve("Bearer stranger")).thenReturn(new FeedAudienceClient.Audience(stranger, Map.of()));
    db.update("insert into moments(id,owner_id,media_key,media_type,created_at) values(?,?,?,0,?)",
        postId, owner, "/posts/media/" + postId, Timestamp.from(Instant.now()));
  }

  @Test void supportsOneReplyLevelAndIdempotentCreation() throws Exception {
    var requestId = UUID.randomUUID();
    var root = created("owner", null, requestId, "Bình luận 💛");
    assertThat(created("owner", null, requestId, "Bình luận 💛")).isEqualTo(root);
    var reply = created("friend", root, UUID.randomUUID(), "Trả lời");
    create("owner", reply, UUID.randomUUID(), "Quá sâu").andExpect(status().isBadRequest());
    list("friend").andExpect(status().isOk()).andExpect(jsonPath("$.items.length()").value(1))
        .andExpect(jsonPath("$.items[0].replyCount").value(1));
    mvc.perform(get(COMMENTS, postId).param("parentId", root.toString()).header("Authorization", "Bearer owner"))
        .andExpect(status().isOk()).andExpect(jsonPath("$.items[0].id").value(reply.toString()));
  }

  @Test void enforcesPostAccessAndValidatesInput() throws Exception {
    mvc.perform(get(COMMENTS, postId)).andExpect(status().isUnauthorized());
    list("stranger").andExpect(status().isNotFound());
    create("stranger", null, UUID.randomUUID(), "Không thấy bài").andExpect(status().isNotFound());
    create("friend", null, UUID.randomUUID(), " ".repeat(10)).andExpect(status().isBadRequest());
    create("friend", null, UUID.randomUUID(), "x".repeat(1001)).andExpect(status().isBadRequest());
    create("friend", UUID.randomUUID(), UUID.randomUUID(), "Sai bài").andExpect(status().isNotFound());
    db.update("update moments set visibility='PRIVATE' where id=?", postId);
    list("owner").andExpect(status().isNotFound());
    db.update("update moments set visibility='FRIENDS', deleted_at=current_timestamp where id=?", postId);
    list("friend").andExpect(status().isNotFound());
  }

  @Test void onlyAuthorEditsAndDeletesAndOwnerCanHideAThread() throws Exception {
    var root = created("friend", null, UUID.randomUUID(), "Bình luận");
    created("owner", root, UUID.randomUUID(), "Phản hồi");
    mvc.perform(patch(COMMENT, postId, root).header("Authorization", "Bearer owner")
        .contentType("application/json").content("{\"body\":\"sửa\"}")).andExpect(status().isForbidden());
    mvc.perform(patch(COMMENT, postId, root).header("Authorization", "Bearer friend")
        .contentType("application/json").content("{\"body\":\"sửa\"}")).andExpect(status().isOk())
        .andExpect(jsonPath("$.body").value("sửa")).andExpect(jsonPath("$.editedAt").isNotEmpty());
    mvc.perform(delete(COMMENT, postId, root).header("Authorization", "Bearer owner"))
        .andExpect(status().isForbidden());
    mvc.perform(put(COMMENT + "/hidden", postId, root).header("Authorization", "Bearer friend"))
        .andExpect(status().isForbidden());
    mvc.perform(put(COMMENT + "/hidden", postId, root).header("Authorization", "Bearer owner"))
        .andExpect(status().isNoContent());
    list("friend").andExpect(status().isOk()).andExpect(jsonPath("$.items").isEmpty());
    mvc.perform(get(COMMENTS, postId).param("parentId", root.toString()).header("Authorization", "Bearer owner"))
        .andExpect(status().isNotFound());
    mvc.perform(delete(COMMENT, postId, root).header("Authorization", "Bearer friend"))
        .andExpect(status().isNoContent());
    assertThat(db.queryForObject("select body from post_comments where id=?", String.class, root)).isNull();
  }

  @Test void cursorsRemainUsableAfterDeletingTheAnchor() throws Exception {
    var older = created("friend", null, UUID.randomUUID(), "Trước");
    var newer = created("friend", null, UUID.randomUUID(), "Sau");
    mvc.perform(get(COMMENTS, postId).param("limit", "1").header("Authorization", "Bearer owner"))
        .andExpect(status().isOk()).andExpect(jsonPath("$.nextCursor").value(newer.toString()));
    mvc.perform(delete(COMMENT, postId, newer).header("Authorization", "Bearer friend"))
        .andExpect(status().isNoContent());
    mvc.perform(get(COMMENTS, postId).param("cursor", newer.toString()).header("Authorization", "Bearer owner"))
        .andExpect(status().isOk()).andExpect(jsonPath("$.items[0].id").value(older.toString()));
  }

  @Test void erasesCommentContentOnAccountDeletion() throws Exception {
    var root = created("friend", null, UUID.randomUUID(), "Nội dung phải được xóa");
    accounts.delete(friend, 1);
    list("owner").andExpect(status().isOk()).andExpect(jsonPath("$.items").isEmpty());
    assertThat(db.queryForObject("select body from post_comments where id=?", String.class, root)).isNull();
    assertThat(db.queryForObject("select author_name from post_comments where id=?", String.class, root)).isEmpty();
    create("friend", null, UUID.randomUUID(), "Phiên đã bị thu hồi").andExpect(status().isForbidden());
  }

  private ResultActions review(UUID id, int version, String decision) throws Exception {
    return review(id, version, decision, "APPROVED".equals(decision) ? "CLEAN" : null);
  }

  private ResultActions review(UUID id, int version, String decision, String level) throws Exception {
    var input = json.createObjectNode().put("version", version).put("status", decision);
    if (level != null) input.put("displayLevel", level);
    return mvc.perform(post("/internal/comment-reviews/{post}/{id}", postId, id)
        .header("Authorization", "Bearer admin").contentType("application/json").content(input.toString()));
  }

  @Test void readsOnlyAdminSelectedLevelsForEachViewerAndMode() throws Exception {
    when(ai.predictComment(friend, "restricted")).thenReturn(new com.loccoc.post_service.service.MomentAiClient.CommentPrediction(
        com.loccoc.post_service.entity.CommentDisplayLevel.CLEAN, 0.999, 0.001, false, "{\"label\":\"CLEAN\"}"));
    UUID clean = approved("friend", null, "ordinary", "CLEAN");
    UUID offensive = approved("friend", null, "offensive", "OFFENSIVE");
    UUID hate = approved("friend", null, "restricted", "HATE");
    approved("friend", clean, "ordinary reply", "CLEAN");
    UUID restrictedReply = approved("friend", clean, "offensive reply", "OFFENSIVE");
    approved("friend", clean, "hate reply", "HATE");
    approved("friend", null, "to hide", "HATE");
    db.update("update post_comments set hidden_at=current_timestamp where body='to hide'");

    assertView("friend", "DEFAULT", false, clean);
    assertView("friend", "EXPANDED", false, clean, offensive);
    view("friend", "ALL").andExpect(status().isForbidden());
    assertView("owner", "DEFAULT", true, clean);
    assertView("owner", "EXPANDED", true, clean, offensive);
    assertView("owner", "ALL", true, clean, offensive, hate);

    assertReplyCount("friend", "DEFAULT", 1);
    assertReplyCount("friend", "EXPANDED", 2);
    assertReplyCount("owner", "ALL", 3);
    view("owner", "DEFAULT", hate, null, 20).andExpect(status().isNotFound());
    view("friend", "EXPANDED", hate, null, 20).andExpect(status().isNotFound());
    view("owner", "ALL", hate, null, 20).andExpect(status().isOk());
    view("friend", "DEFAULT", clean, restrictedReply, 1).andExpect(status().isNotFound());
    view("owner", "ALL", null, hate, 1).andExpect(status().isOk())
        .andExpect(jsonPath("$.items[0].id").value(offensive.toString()));
    assertThat(db.queryForObject("select display_level from comment_reviews where comment_id=?", String.class, hate))
        .isEqualTo("HATE");
  }

  @Test void replyRequiresAccessToTheParentInTheSelectedMode() throws Exception {
    UUID parent = approved("friend", null, "limited thread", "OFFENSIVE");
    create("owner", parent, UUID.randomUUID(), "reply").andExpect(status().isNotFound());
    var response = mvc.perform(post(COMMENTS, postId).param("view", "EXPANDED")
        .header("Authorization", "Bearer owner").contentType("application/json")
        .content(json.writeValueAsString(Map.of(
            "parentId", parent, "requestId", UUID.randomUUID(), "body", "reply"))));
    response.andExpect(status().isCreated()).andExpect(jsonPath("$.moderationStatus").value("PENDING_REVIEW"));
  }

  @Test void countsOnlyApprovedCleanAndOffensiveCommentsInAccessibleThreads() throws Exception {
    UUID clean = approved("friend", null, "clean", "CLEAN");
    UUID offensive = approved("friend", null, "offensive thread", "CLEAN");
    approved("friend", clean, "offensive reply", "OFFENSIVE");
    approved("friend", offensive, "clean reply in offensive thread", "CLEAN");
    db.update("update post_comments set display_level='OFFENSIVE' where id=?", offensive);
    approved("owner", clean, "hate reply", "HATE");
    UUID deletedReply = approved("friend", clean, "deleted reply", "CLEAN");
    mvc.perform(delete(COMMENT, postId, deletedReply).header("Authorization", "Bearer friend"))
        .andExpect(status().isNoContent());
    var hate = approved("owner", null, "hate thread", "CLEAN");
    approved("friend", hate, "clean reply in hate thread", "CLEAN");
    db.update("update post_comments set display_level='HATE' where id=?", hate);
    var pending = create("friend", null, UUID.randomUUID(), "pending").andExpect(status().isCreated())
        .andReturn().getResponse();
    UUID unknown = UUID.fromString(json.readTree(pending.getContentAsString()).path("id").asText());
    db.update("update post_comments set moderation_status='UNKNOWN' where id=?", unknown);
    create("friend", null, UUID.randomUUID(), "awaiting review").andExpect(status().isCreated());

    view("friend", "EXPANDED", null, null, 1).andExpect(status().isOk())
        .andExpect(jsonPath("$.commentCount").value(4)).andExpect(jsonPath("$.nextCursor").isNotEmpty());
    view("owner", "ALL").andExpect(jsonPath("$.commentCount").value(4));
    view("friend", "DEFAULT", clean, null, 1).andExpect(jsonPath("$.commentCount").value(4));
    var emptyPost = UUID.randomUUID();
    db.update("insert into moments(id,owner_id,media_key,media_type,created_at) values(?,?,?,0,?)",
        emptyPost, friend, "/posts/media/" + emptyPost, Timestamp.from(Instant.now().minusSeconds(60)));
    mvc.perform(get("/posts/feed").header("Authorization", "Bearer friend"))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.data[0].commentCount").value(4))
        .andExpect(jsonPath("$.data[1].commentCount").value(0));

    mvc.perform(put(COMMENT + "/hidden", postId, offensive).header("Authorization", "Bearer owner"))
        .andExpect(status().isNoContent());
    list("owner").andExpect(jsonPath("$.commentCount").value(2));
    mvc.perform(get("/posts/feed").param("ownerId", owner.toString()).header("Authorization", "Bearer owner"))
        .andExpect(status().isOk()).andExpect(jsonPath("$.data[0].commentCount").value(2));
    mvc.perform(patch(COMMENT, postId, clean).header("Authorization", "Bearer friend")
        .contentType("application/json").content("{\"body\":\"requires another review\"}"))
        .andExpect(status().isOk());
    list("friend").andExpect(jsonPath("$.commentCount").value(0));
  }

  private UUID approved(String token, UUID parent, String body, String level) throws Exception {
    var response = create(token, parent, UUID.randomUUID(), body)
        .andExpect(status().isCreated()).andReturn().getResponse();
    UUID id = UUID.fromString(json.readTree(response.getContentAsString()).get("id").asText());
    review(id, 1, "APPROVED", level).andExpect(status().isNoContent());
    return id;
  }

  private ResultActions view(String token, String mode) throws Exception {
    return view(token, mode, null, null, 20);
  }

  private ResultActions view(String token, String mode, UUID parent, UUID cursor, int limit) throws Exception {
    var request = get(COMMENTS, postId).header("Authorization", "Bearer " + token)
        .param("view", mode).param("limit", Integer.toString(limit));
    if (parent != null) request.param("parentId", parent.toString());
    if (cursor != null) request.param("cursor", cursor.toString());
    return mvc.perform(request);
  }

  private void assertView(String token, String mode, boolean canViewAll, UUID... ids) throws Exception {
    var response = view(token, mode).andExpect(status().isOk())
        .andExpect(jsonPath("$.canViewAll").value(canViewAll)).andReturn().getResponse();
    assertThat(json.readTree(response.getContentAsString()).path("items").values())
        .extracting(item -> UUID.fromString(item.path("id").asText())).containsExactlyInAnyOrder(ids);
  }

  private void assertReplyCount(String token, String mode, int count) throws Exception {
    var response = view(token, mode).andExpect(status().isOk()).andReturn().getResponse();
    var roots = json.readTree(response.getContentAsString()).path("items").values();
    assertThat(roots).filteredOn(item -> "ordinary".equals(item.path("body").asText()))
        .singleElement().satisfies(item -> assertThat(item.path("replyCount").asInt()).isEqualTo(count));
  }

  @Test void manualQueueProtectsPendingContentAndRejectsStaleDecisions() throws Exception {
    var request = UUID.randomUUID();
    var pending = create("friend", null, request, "hello").andExpect(status().isCreated())
        .andExpect(jsonPath("$.moderationStatus").value("PENDING_REVIEW")).andReturn().getResponse();
    UUID id = UUID.fromString(json.readTree(pending.getContentAsString()).get("id").asText());
    list("owner").andExpect(jsonPath("$.items").isEmpty());
    list("friend").andExpect(jsonPath("$.items[0].moderationStatus").value("PENDING_REVIEW"));
    create("friend", null, request, "hello").andExpect(jsonPath("$.id").value(id.toString()));
    org.mockito.Mockito.verify(ai).predictComment(friend, "hello");
    mvc.perform(get("/internal/comment-reviews").header("Authorization", "Bearer friend"))
        .andExpect(status().isForbidden());
    mvc.perform(get("/internal/comment-reviews").header("Authorization", "Bearer admin"))
        .andExpect(status().isOk());
    create("owner", id, UUID.randomUUID(), "reply").andExpect(status().isNotFound());
    review(id, 1, "APPROVED", null).andExpect(status().isBadRequest());
    review(id, 1, "REJECTED", "HATE").andExpect(status().isBadRequest());
    review(id, 1, "APPROVED").andExpect(status().isNoContent());
    list("owner").andExpect(jsonPath("$.items[0].body").value("hello"));
    mvc.perform(patch(COMMENT, postId, id).header("Authorization", "Bearer friend")
        .contentType("application/json").content("{\"body\":\"changed\"}")).andExpect(status().isOk());
    review(id, 1, "APPROVED").andExpect(status().isConflict());
    list("owner").andExpect(jsonPath("$.items").isEmpty());
    review(id, 2, "REJECTED").andExpect(status().isNoContent());
    list("friend").andExpect(jsonPath("$.items[0].moderationStatus").value("REJECTED"));
    list("owner").andExpect(jsonPath("$.items").isEmpty());
  }

  @Test
  @org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable(named="TEST_LIVE_MODERATION", matches="true")
  void liveCheckpointIsSavedBeforeManualApproval() throws Exception {
    var environment = new org.springframework.mock.env.MockEnvironment()
        .withProperty("post.ai-token", System.getenv("AI_SERVICE_TOKEN"))
        .withProperty("post.ai-actor-secret", System.getenv("AI_ACTOR_SECRET"))
        .withProperty("post.ai-url", System.getenv("POST_AI_SERVICE_URL"));
    var live = new com.loccoc.post_service.service.MomentAiClient(environment);
    when(ai.predictComment(friend, "Ảnh đẹp quá")).thenAnswer(invocation -> live.predictComment(friend, "Ảnh đẹp quá"));
    var response = create("friend", null, UUID.randomUUID(), "Ảnh đẹp quá")
        .andExpect(status().isCreated()).andExpect(jsonPath("$.moderationStatus").value("PENDING_REVIEW"))
        .andReturn().getResponse();
    UUID id = UUID.fromString(json.readTree(response.getContentAsString()).get("id").asText());
    var prediction = json.readTree(db.queryForObject("select prediction from post_comments where id=?", String.class, id));
    assertThat(prediction.path("model_version").asText()).isEqualTo("loccoc-hsd-v1.2@visobert-v12-colab-10e-01-epoch-02");
    assertThat(db.queryForObject("select moderation_policy from post_comments where id=?", String.class, id))
        .isEqualTo("manual-v1");
    assertThat(prediction.path("probabilities").size()).isEqualTo(3);
    list("owner").andExpect(jsonPath("$.items").isEmpty());
    review(id, 1, "APPROVED").andExpect(status().isNoContent());
    list("owner").andExpect(jsonPath("$.items[0].id").value(id.toString()));
  }

  private ResultActions list(String token) throws Exception {
    return mvc.perform(get(COMMENTS, postId).header("Authorization", "Bearer " + token));
  }

  private ResultActions create(String token, UUID parent, UUID requestId, String body) throws Exception {
    var input = json.createObjectNode().put("requestId", requestId.toString()).put("body", body);
    if (parent != null) input.put("parentId", parent.toString());
    return mvc.perform(post(COMMENTS, postId).header("Authorization", "Bearer " + token)
        .contentType("application/json").content(input.toString()));
  }

  private UUID created(String token, UUID parent, UUID requestId, String body) throws Exception {
    var response = create(token, parent, requestId, body).andExpect(status().isCreated())
        .andExpect(header().string("Cache-Control", "no-store")).andReturn().getResponse();
    var item = json.readTree(response.getContentAsString());
    var id = UUID.fromString(item.get("id").asText());
    if ("PENDING_REVIEW".equals(item.get("moderationStatus").asText())) {
      review(id, item.get("contentVersion").asInt(), "APPROVED").andExpect(status().isNoContent());
    }
    return id;
  }
}
