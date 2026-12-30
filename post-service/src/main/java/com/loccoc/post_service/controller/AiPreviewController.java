package com.loccoc.post_service.controller;

import com.loccoc.post_service.dto.AiPreviewRequest;
import com.loccoc.post_service.service.AiImageClient;
import com.loccoc.post_service.service.AiPreviewService;
import jakarta.validation.Valid;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Xem trước ảnh đã chỉnh bằng AI. Kết quả chỉ trả về cho client, không tạo bài đăng. */
@RestController
@RequestMapping("/posts/photos/enhance")
public class AiPreviewController {

  private final AiPreviewService service;

  public AiPreviewController(AiPreviewService service) {
    this.service = service;
  }

  @PostMapping
  public ResponseEntity<AiImageClient.Result> enhance(
      @Valid @RequestBody AiPreviewRequest request,
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token) {
    return ResponseEntity.ok()
        .cacheControl(CacheControl.noStore())
        .body(service.enhance(request, token));
  }
}
