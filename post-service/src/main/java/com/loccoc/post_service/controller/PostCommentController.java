package com.loccoc.post_service.controller;

import com.loccoc.post_service.dto.PostCommentResponse;
import com.loccoc.post_service.dto.PostCommentResponse.View;
import com.loccoc.post_service.service.PostCommentService;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/posts/{postId}/comments")
public class PostCommentController {
  private final PostCommentService comments;

  public PostCommentController(PostCommentService comments) {
    this.comments = comments;
  }

  @GetMapping
  public ResponseEntity<PostCommentResponse.Page> list(
      @RequestHeader(value = "Authorization", required = false) String token, @PathVariable UUID postId,
      @RequestParam(required = false) UUID parentId, @RequestParam(required = false) UUID cursor,
      @RequestParam(defaultValue = "20") int limit, @RequestParam(defaultValue = "DEFAULT") View view) {
    return ResponseEntity.ok().cacheControl(CacheControl.noStore())
        .body(comments.list(token, postId, parentId, cursor, limit, view));
  }

  @PostMapping
  public ResponseEntity<PostCommentResponse> create(
      @RequestHeader(value = "Authorization", required = false) String token, @PathVariable UUID postId,
      @RequestBody PostCommentResponse.Create request, @RequestParam(defaultValue = "DEFAULT") View view) {
    return ResponseEntity.status(HttpStatus.CREATED).cacheControl(CacheControl.noStore())
        .body(comments.create(token, postId, request, view));
  }

  @PatchMapping("/{commentId}")
  public ResponseEntity<PostCommentResponse> edit(
      @RequestHeader(value = "Authorization", required = false) String token, @PathVariable UUID postId,
      @PathVariable UUID commentId, @RequestBody PostCommentResponse.Edit request,
      @RequestParam(defaultValue = "DEFAULT") View view) {
    return ResponseEntity.ok().cacheControl(CacheControl.noStore())
        .body(comments.edit(token, postId, commentId, request.body(), view));
  }

  @DeleteMapping("/{commentId}")
  public ResponseEntity<Void> delete(
      @RequestHeader(value = "Authorization", required = false) String token, @PathVariable UUID postId,
      @PathVariable UUID commentId) {
    comments.delete(token, postId, commentId);
    return ResponseEntity.noContent().cacheControl(CacheControl.noStore()).build();
  }

  @PutMapping("/{commentId}/moderation")
  public ResponseEntity<PostCommentResponse> moderate(
      @RequestHeader(value = "Authorization", required = false) String token, @PathVariable UUID postId,
      @PathVariable UUID commentId, @RequestBody PostCommentResponse.Moderate request,
      @RequestParam(defaultValue = "DEFAULT") View view) {
    return ResponseEntity.ok().cacheControl(CacheControl.noStore())
        .body(comments.moderate(token, postId, commentId, request, view));
  }

  @PutMapping("/{commentId}/hidden")
  public ResponseEntity<Void> hide(
      @RequestHeader(value = "Authorization", required = false) String token, @PathVariable UUID postId,
      @PathVariable UUID commentId) {
    comments.hide(token, postId, commentId);
    return ResponseEntity.noContent().cacheControl(CacheControl.noStore()).build();
  }
}
