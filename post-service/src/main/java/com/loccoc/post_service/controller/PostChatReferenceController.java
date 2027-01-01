package com.loccoc.post_service.controller;

import com.loccoc.post_service.dto.ChatPostReference;
import com.loccoc.post_service.service.PostChatReferenceService;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Cung cấp thông tin bài đăng để đính kèm khi trả lời bài đó qua tin nhắn. */
@RestController
@RequestMapping("/posts")
public class PostChatReferenceController {

  private final PostChatReferenceService service;

  public PostChatReferenceController(PostChatReferenceService service) {
    this.service = service;
  }

  @GetMapping("/{id}/chat-reference")
  public ResponseEntity<ChatPostReference> get(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @PathVariable UUID id) {
    return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(service.get(token, id));
  }
}
