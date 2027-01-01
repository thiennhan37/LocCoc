package com.loccoc.post_service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.loccoc.post_service.repository.MediaJobRepository;
import com.loccoc.post_service.repository.PostRepository;
import com.loccoc.post_service.service.FeedAudienceClient;
import com.loccoc.post_service.service.MediaWorker;
import com.loccoc.post_service.service.PhotoStorage;
import com.loccoc.post_service.service.UserIdentityClient;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import javax.imageio.ImageIO;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

@SpringBootTest(properties = {
    "spring.datasource.url=jdbc:h2:mem:video-tests;MODE=PostgreSQL;DB_CLOSE_DELAY=-1",
    "spring.datasource.username=sa",
    "spring.datasource.password=",
    "spring.jpa.hibernate.ddl-auto=create-drop"
})
@AutoConfigureMockMvc
class VideoPostApiTests {
  @Autowired MockMvc mvc;
  @Autowired PostRepository repository;
  @Autowired MediaJobRepository jobs;
  @Autowired MediaWorker worker;
  @MockitoBean PhotoStorage storage;
  @MockitoBean UserIdentityClient identity;
  @MockitoBean FeedAudienceClient audience;

  final Map<UUID, PhotoStorage.StoredVideo> videos = new HashMap<>();
  final UUID owner = UUID.randomUUID();
  final UUID friend = UUID.randomUUID();

  @BeforeEach
  void setup() {
    jobs.deleteAll();
    repository.deleteAll();
    videos.clear();
    when(identity.resolve("Bearer valid")).thenReturn(owner);
    when(identity.resolve(null)).thenThrow(
        new com.loccoc.post_service.exception.AppException(
            com.loccoc.post_service.exception.ErrorCode.UNAUTHENTICATED));
    var authors = Map.of(
        owner, new FeedAudienceClient.Author(owner, "owner", null),
        friend, new FeedAudienceClient.Author(friend, "friend", null));
    when(audience.resolve("Bearer valid"))
        .thenReturn(new FeedAudienceClient.Audience(owner, authors));
    when(audience.resolve("Bearer friend"))
        .thenReturn(new FeedAudienceClient.Audience(friend, authors));
    doAnswer(c -> {
      videos.put(c.getArgument(0), new PhotoStorage.StoredVideo(c.getArgument(1), c.getArgument(2)));
      return true;
    }).when(storage).saveVideo(any(), any(), any(), any(), any());
    when(storage.readVideo(any())).thenAnswer(c -> {
      var stored = videos.get(c.getArgument(0));
      if (stored == null) {
        throw new com.loccoc.post_service.exception.AppException(
            com.loccoc.post_service.exception.ErrorCode.ROUTE_NOT_FOUND);
      }
      return stored;
    });
    doAnswer(c -> {
      videos.remove(c.getArgument(0));
      return null;
    }).when(storage).discardVideo(any());
  }

  static byte[] box(String type, byte[] payload) {
    ByteBuffer buf = ByteBuffer.allocate(8 + payload.length).order(ByteOrder.BIG_ENDIAN);
    buf.putInt(8 + payload.length);
    buf.put(type.getBytes(StandardCharsets.ISO_8859_1));
    buf.put(payload);
    return buf.array();
  }

  static byte[] syntheticVideo(
      String brand, long durationMs, int width, int height, boolean rotated90, String handler) {
    ByteBuffer ftypPayload = ByteBuffer.allocate(16).order(ByteOrder.BIG_ENDIAN);
    ftypPayload.put(brand.getBytes(StandardCharsets.ISO_8859_1));
    ftypPayload.putInt(0);
    ftypPayload.put(brand.getBytes(StandardCharsets.ISO_8859_1));
    ftypPayload.put("    ".getBytes(StandardCharsets.ISO_8859_1));
    byte[] ftyp = box("ftyp", ftypPayload.array());

    ByteBuffer mvhdPayload = ByteBuffer.allocate(24).order(ByteOrder.BIG_ENDIAN);
    mvhdPayload.putInt(0); // version 0 + flags
    mvhdPayload.putInt(0); // ctime
    mvhdPayload.putInt(0); // mtime
    mvhdPayload.putInt(1000); // timescale = 1000 Hz
    mvhdPayload.putInt((int) durationMs);
    mvhdPayload.putInt(0);
    byte[] mvhd = box("mvhd", mvhdPayload.array());

    ByteBuffer tkhdPayload = ByteBuffer.allocate(84).order(ByteOrder.BIG_ENDIAN);
    tkhdPayload.putInt(0x00000007); // version 0 + enabled flags
    tkhdPayload.putInt(0);
    tkhdPayload.putInt(0);
    tkhdPayload.putInt(1); // track_id
    tkhdPayload.putInt(0);
    tkhdPayload.putInt((int) durationMs);
    tkhdPayload.putLong(0L); // reserved[2]
    tkhdPayload.putLong(0L); // layer, altGroup, volume, reserved
    if (rotated90) {
      // [0, 1, 0, -1, 0, 0, 0, 0, 1] in 16.16/2.30 fixed point
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0x00010000);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0xFFFF0000);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0x40000000);
    } else {
      tkhdPayload.putInt(0x00010000);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0x00010000);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0);
      tkhdPayload.putInt(0x40000000);
    }
    tkhdPayload.putInt(width << 16);
    tkhdPayload.putInt(height << 16);
    byte[] tkhd = box("tkhd", tkhdPayload.array());

    ByteBuffer mdhdPayload = ByteBuffer.allocate(24).order(ByteOrder.BIG_ENDIAN);
    mdhdPayload.putInt(0);
    mdhdPayload.putInt(0);
    mdhdPayload.putInt(0);
    mdhdPayload.putInt(1000);
    mdhdPayload.putInt((int) durationMs);
    mdhdPayload.putInt(0);
    byte[] mdhd = box("mdhd", mdhdPayload.array());

    ByteBuffer hdlrPayload = ByteBuffer.allocate(16).order(ByteOrder.BIG_ENDIAN);
    hdlrPayload.putInt(0);
    hdlrPayload.putInt(0);
    hdlrPayload.put(handler.getBytes(StandardCharsets.ISO_8859_1));
    hdlrPayload.putInt(0);
    byte[] hdlr = box("hdlr", hdlrPayload.array());

    ByteArrayOutputStream mdiaOut = new ByteArrayOutputStream();
    mdiaOut.writeBytes(mdhd);
    mdiaOut.writeBytes(hdlr);
    byte[] mdia = box("mdia", mdiaOut.toByteArray());

    ByteArrayOutputStream trakOut = new ByteArrayOutputStream();
    trakOut.writeBytes(tkhd);
    trakOut.writeBytes(mdia);
    byte[] trak = box("trak", trakOut.toByteArray());

    ByteArrayOutputStream moovOut = new ByteArrayOutputStream();
    moovOut.writeBytes(mvhd);
    moovOut.writeBytes(trak);
    byte[] moov = box("moov", moovOut.toByteArray());

    byte[] mdat = box("mdat", new byte[] {1, 2, 3, 4, 5, 6, 7, 8});

    // Place mdat BEFORE moov just like native mobile camera recorders before faststart.
    ByteArrayOutputStream file = new ByteArrayOutputStream();
    file.writeBytes(ftyp);
    file.writeBytes(mdat);
    file.writeBytes(moov);
    return file.toByteArray();
  }

  String body(UUID id, byte[] video, String caption) {
    return "{\"requestId\":\"%s\",\"ownerId\":\"%s\",\"videoBase64\":\"%s\",\"caption\":\"%s\"}"
        .formatted(id, owner, Base64.getEncoder().encodeToString(video), caption);
  }

  @Test
  void publishesUpToSevenSecondsReadsBackPreviewAndCleansUpOnDelete() throws Exception {
    UUID id = UUID.randomUUID();
    byte[] mp4 = syntheticVideo("mp42", 7_000L, 1280, 720, true, "vide");
    String payload = body(id, mp4, "Khoảnh khắc 7s");

    for (int i = 0; i < 2; i++) {
      mvc.perform(post("/posts/videos")
              .header("Authorization", "Bearer valid")
              .contentType("application/json")
              .content(payload))
          .andExpect(status().isCreated())
          .andExpect(jsonPath("id").value(id.toString()))
          .andExpect(jsonPath("mediaType").value(1))
          .andExpect(jsonPath("durationMs").value(7000))
          .andExpect(jsonPath("width").value(720))
          .andExpect(jsonPath("height").value(1280))
          .andExpect(jsonPath("caption").value("Khoảnh khắc 7s"));
    }
    assertThat(repository.count()).isEqualTo(1);
    assertThat(videos).containsKey(id);

    mvc.perform(get("/posts/media/{id}", id).header("Authorization", "Bearer friend"))
        .andExpect(status().isOk())
        .andExpect(content().contentType("video/mp4"))
        .andExpect(content().bytes(mp4));

    byte[] previewCard = mvc.perform(
            get("/posts/media/{id}", id)
                .param("preview", "true")
                .header("Authorization", "Bearer friend"))
        .andExpect(status().isOk())
        .andExpect(content().contentType("image/jpeg"))
        .andReturn()
        .getResponse()
        .getContentAsByteArray();
    assertThat(ImageIO.read(new ByteArrayInputStream(previewCard))).isNotNull();

    mvc.perform(get("/posts/feed").header("Authorization", "Bearer friend"))
        .andExpect(status().isOk())
        .andExpect(jsonPath("data[0].id").value(id.toString()))
        .andExpect(jsonPath("data[0].mediaType").value(1))
        .andExpect(jsonPath("data[0].durationMs").value(7000));

    mvc.perform(get("/moments").header("Authorization", "Bearer valid"))
        .andExpect(status().isOk())
        .andExpect(jsonPath("items[0].id").value(id.toString()))
        .andExpect(jsonPath("items[0].mediaType").value(1))
        .andExpect(jsonPath("items[0].durationMs").value(7000));

    mvc.perform(post("/posts/videos")
            .header("Authorization", "Bearer valid")
            .contentType("application/json")
            .content(body(id, mp4, "Khác caption")))
        .andExpect(status().isConflict());

    mvc.perform(delete("/posts/{id}", id)
            .header("Authorization", "Bearer valid")
            .param("ownerId", owner.toString()))
        .andExpect(status().isNoContent());
    mvc.perform(get("/posts/media/{id}", id).header("Authorization", "Bearer valid"))
        .andExpect(status().isNotFound());

    for (int i = 0; i < 4; i++) worker.runOne();
    verify(storage).discardVideo(id);
    assertThat(videos).doesNotContainKey(id);
  }

  @Test
  void momentImageOfVideoDeclaresItsRealContentType() throws Exception {
    UUID id = UUID.randomUUID();
    mvc.perform(post("/posts/videos")
            .header("Authorization", "Bearer valid")
            .contentType("application/json")
            .content(body(id, syntheticVideo("mp42", 3_000L, 720, 720, false, "vide"), "clip")))
        .andExpect(status().isCreated());

    byte[] card = mvc.perform(
            get("/moments/{id}/image", id).header("Authorization", "Bearer valid"))
        .andExpect(status().isOk())
        .andExpect(content().contentType("image/jpeg"))
        .andReturn()
        .getResponse()
        .getContentAsByteArray();
    // Hai byte đầu của mọi file JPEG là FF D8.
    assertThat(card).startsWith((byte) 0xFF, (byte) 0xD8);
  }

  @Test
  void acceptsQuickTimeMovWithinSevenSeconds() throws Exception {
    UUID id = UUID.randomUUID();
    byte[] mov = syntheticVideo("qt  ", 4_200L, 720, 720, false, "vide");
    mvc.perform(post("/posts/videos")
            .header("Authorization", "Bearer valid")
            .contentType("application/json")
            .content(body(id, mov, "iOS clip")))
        .andExpect(status().isCreated())
        .andExpect(jsonPath("durationMs").value(4200));

    mvc.perform(get("/posts/media/{id}", id).header("Authorization", "Bearer valid"))
        .andExpect(status().isOk())
        .andExpect(content().contentType("video/quicktime"));
  }

  @Test
  void rejectsVideosLongerThanSevenSecondsAndInvalidContainers() throws Exception {
    List<byte[]> rejected = List.of(
        syntheticVideo("mp42", 7_500L, 720, 1280, false, "vide"),
        syntheticVideo("mp42", 8_000L, 720, 1280, false, "vide"),
        syntheticVideo("mp42", 0L, 720, 1280, false, "vide"),
        syntheticVideo("mp42", 3_000L, 720, 1280, false, "soun"),
        syntheticVideo("avi ", 3_000L, 720, 1280, false, "vide"),
        "not-a-video-container-at-all-1234567890".getBytes(StandardCharsets.UTF_8));

    for (byte[] bad : rejected) {
      mvc.perform(post("/posts/videos")
              .header("Authorization", "Bearer valid")
              .contentType("application/json")
              .content(body(UUID.randomUUID(), bad, "Rejected")))
          .andExpect(status().isBadRequest())
          .andExpect(jsonPath("code").exists());
    }
    assertThat(repository.count()).isZero();
    assertThat(videos).isEmpty();
  }

  @Test
  void enforcesVideoBodyLimitBeforeJsonParsing() throws Exception {
    mvc.perform(post("/posts/videos")
            .header("Authorization", "Bearer valid")
            .contentType("application/json")
            .content("x".repeat(22 * 1024 * 1024 + 1)))
        .andExpect(status().isPayloadTooLarge())
        .andExpect(jsonPath("code").value(1102));
  }
}
