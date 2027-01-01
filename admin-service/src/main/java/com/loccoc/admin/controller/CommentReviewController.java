package com.loccoc.admin.controller;

import java.util.UUID;
import com.loccoc.admin.service.CommentReviewClient;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/admin/comment-reviews")
public class CommentReviewController {
    private final CommentReviewClient client;
    public CommentReviewController(CommentReviewClient client) { this.client = client; }

    @GetMapping
    public ResponseEntity<String> queue(@RequestHeader("Authorization") String token) {
        return client.queue(token);
    }
    @PostMapping("/{postId}/{id}")
    public ResponseEntity<String> decide(@RequestHeader("Authorization") String token,
            @PathVariable UUID postId, @PathVariable UUID id, @RequestBody CommentReviewClient.Decision decision) {
        return client.decide(token, postId, id, decision);
    }
}
