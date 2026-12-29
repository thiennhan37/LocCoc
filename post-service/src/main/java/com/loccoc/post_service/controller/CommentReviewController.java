package com.loccoc.post_service.controller;

import com.loccoc.post_service.service.*;
import java.util.*;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;

@RestController
@ConditionalOnProperty(name = "post.comment-manual-review-enabled", havingValue = "true")
@RequestMapping("/internal/comment-reviews")
public class CommentReviewController {
  private final CommentReviewerAccess access;
  private final CommentReviewService reviews;
  public CommentReviewController(CommentReviewerAccess access, CommentReviewService reviews) {
    this.access = access;
    this.reviews = reviews;
  }
  @GetMapping
  public ResponseEntity<List<CommentReviewService.Item>> queue(@RequestHeader("Authorization") String token) {
    access.requireAdmin(token);
    return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(reviews.queue());
  }
  @PostMapping("/{postId}/{id}")
  public ResponseEntity<Void> decide(@RequestHeader("Authorization") String token, @PathVariable UUID postId,
      @PathVariable UUID id, @RequestBody CommentReviewService.Decision decision) {
    reviews.decide(access.requireAdmin(token), postId, id, decision);
    return ResponseEntity.noContent().cacheControl(CacheControl.noStore()).build();
  }
}
