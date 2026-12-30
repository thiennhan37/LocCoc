package com.loccoc.post_service.controller;

import com.loccoc.post_service.dto.PhotoPostRequest;
import com.loccoc.post_service.dto.PostResponse;
import com.loccoc.post_service.dto.VideoPostRequest;
import com.loccoc.post_service.service.PhotoPostService;
import jakarta.validation.Valid;
import java.net.URI;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Đăng ảnh/video cho bạn bè và tải file media về. */
@RestController
@RequestMapping("/posts")
public class PhotoPostController {

  private final PhotoPostService service;

  public PhotoPostController(PhotoPostService service) {
    this.service = service;
  }

  @PostMapping("/photos")
  public ResponseEntity<PostResponse> publish(
      @Valid @RequestBody PhotoPostRequest request,
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token) {
    return created(service.publish(request, token));
  }

  @PostMapping("/videos")
  public ResponseEntity<PostResponse> publishVideo(
      @Valid @RequestBody VideoPostRequest request,
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token) {
    return created(service.publishVideo(request, token));
  }

  /** Tải media gốc, hoặc bản xem trước nhẹ hơn khi {@code preview=true}. */
  @GetMapping("/media/{id}")
  public ResponseEntity<byte[]> read(
      @PathVariable UUID id,
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @RequestParam(defaultValue = "false") boolean preview) {
    var media = service.readMedia(id, token, preview);
    return ResponseEntity.ok()
        .contentType(media.contentType())
        .cacheControl(CacheControl.noStore())
        .header("X-Content-Type-Options", "nosniff")
        .body(media.bytes());
  }

  private ResponseEntity<PostResponse> created(PostResponse post) {
    return ResponseEntity.created(URI.create("/posts/" + post.id())).body(post);
  }
}
