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
    "spring.jpa.hibernate.ddl-auto=create-drop"
})
@AutoConfigureMockMvc
class PostCommentApiTests {
  private static final String COMMENTS = "/posts/{postId}/comments";
  private static final String COMMENT = COMMENTS + "/{commentId}";
  @Autowired MockMvc mvc;
  @Autowired JdbcTemplate db;
  @Autowired PostAccounts accounts;
  @MockitoBean FeedAudienceClient audience;
  private final JsonMapper json = JsonMapper.builder().build();
  private final UUID owner = UUID.randomUUID();
  private final UUID friend = UUID.randomUUID();
  private final UUID stranger = UUID.randomUUID();
  private final UUID postId = UUID.randomUUID();

  @BeforeEach void setUp() {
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
    return UUID.fromString(json.readTree(response.getContentAsString()).get("id").asText());
  }
}
