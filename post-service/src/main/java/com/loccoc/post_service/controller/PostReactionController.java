package com.loccoc.post_service.controller;

import com.loccoc.post_service.dto.PostReactionSummary;
import com.loccoc.post_service.dto.SetPostReactionRequest;
import com.loccoc.post_service.service.PostReactionService;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Thả cảm xúc (emoji) vào bài. Cả ba endpoint đều trả về bảng tổng hợp mới nhất. */
@RestController
@RequestMapping("/posts")
public class PostReactionController {

  private final PostReactionService service;

  public PostReactionController(PostReactionService service) {
    this.service = service;
  }

  @GetMapping("/{id}/reactions")
  public ResponseEntity<PostReactionSummary> get(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @PathVariable UUID id) {
    return noStore(service.get(token, id));
  }

  @PutMapping("/{id}/reaction")
  public ResponseEntity<PostReactionSummary> set(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @PathVariable UUID id,
      @RequestBody SetPostReactionRequest request) {
    return noStore(service.set(token, id, request.emoji()));
  }

  @DeleteMapping("/{id}/reaction")
  public ResponseEntity<PostReactionSummary> remove(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @PathVariable UUID id) {
    return noStore(service.remove(token, id));
  }

  private ResponseEntity<PostReactionSummary> noStore(PostReactionSummary summary) {
    return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(summary);
  }
}
