package com.loccoc.post_service.controller;

import com.loccoc.post_service.dto.*;
import com.loccoc.post_service.service.PhotoPostService;
import jakarta.validation.Valid;
import java.net.URI;
import java.util.UUID;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/posts")
public class PhotoPostController {
  private final PhotoPostService service;
  public PhotoPostController(PhotoPostService service) { this.service=service; }
  @PostMapping("/photos")
  public ResponseEntity<PostResponse> publish(@Valid @RequestBody PhotoPostRequest request, @RequestHeader(value="Authorization", required=false) String authorization) {
    var post=service.publish(request, authorization);
    return ResponseEntity.created(URI.create("/posts/"+post.id())).body(post);
  }
  @PostMapping("/videos")
  public ResponseEntity<PostResponse> publishVideo(@Valid @RequestBody VideoPostRequest request, @RequestHeader(value="Authorization", required=false) String authorization) {
    var post=service.publishVideo(request, authorization);
    return ResponseEntity.created(URI.create("/posts/"+post.id())).body(post);
  }
  @GetMapping("/media/{id}")
  public ResponseEntity<byte[]> read(@PathVariable UUID id,@RequestHeader(value="Authorization",required=false) String token,
      @RequestParam(defaultValue="false") boolean preview) {
    var media=service.readMedia(id,token,preview);
    return ResponseEntity.ok().contentType(media.contentType()).cacheControl(CacheControl.noStore())
        .header("X-Content-Type-Options","nosniff").body(media.bytes());
  }
}
