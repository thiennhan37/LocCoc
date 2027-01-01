package com.loccoc.post_service.controller;

import com.loccoc.post_service.dto.MomentRequest;
import com.loccoc.post_service.dto.MomentSearch;
import com.loccoc.post_service.service.MomentService;
import jakarta.validation.Valid;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * Thư viện ảnh cá nhân (moment). Mọi endpoint chỉ thao tác trên dữ liệu của chính người gọi.
 *
 * <p>Tạo một moment gồm hai bước: {@link #create} để lưu thông tin (trạng thái nháp), sau đó {@link
 * #upload} để gửi ảnh và kích hoạt.
 */
@RestController
@RequestMapping("/moments")
public class MomentController {

  private final MomentService service;

  public MomentController(MomentService service) {
    this.service = service;
  }

  @PostMapping
  @ResponseStatus(HttpStatus.CREATED)
  public Map<String, Object> create(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @Valid @RequestBody MomentRequest body) {
    return service.create(token, body);
  }

  @GetMapping
  public Map<String, Object> list(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @RequestParam(defaultValue = "20") int limit,
      @RequestParam(required = false) String cursor) {
    return service.list(token, limit, cursor);
  }

  @GetMapping("/{id}")
  public Map<String, Object> get(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @PathVariable UUID id) {
    return service.get(token, id);
  }

  @PutMapping("/{id}/image")
  public Map<String, Object> upload(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @PathVariable UUID id,
      @RequestHeader(HttpHeaders.CONTENT_TYPE) String mimeType,
      @RequestBody byte[] bytes) {
    return service.upload(token, id, bytes, mimeType);
  }

  @GetMapping("/{id}/image")
  public ResponseEntity<byte[]> image(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @PathVariable UUID id) {
    var media = service.image(token, id);
    return ResponseEntity.ok()
        .contentType(media.contentType())
        .cacheControl(CacheControl.noStore())
        .header("X-Content-Type-Options", "nosniff")
        .body(media.bytes());
  }

  @DeleteMapping("/{id}")
  public Map<String, Object> remove(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @PathVariable UUID id) {
    service.remove(token, id);
    return Map.of("deleted", true);
  }

  /** Yêu cầu đánh chỉ mục lại cho tìm kiếm bằng AI, dùng khi lần trước thất bại. */
  @PostMapping("/{id}/retry-index")
  public Map<String, Object> retry(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @PathVariable UUID id) {
    service.retry(token, id);
    return Map.of("indexStatus", "pending");
  }

  @PostMapping("/search")
  public Map<String, Object> search(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @Valid @RequestBody MomentSearch body) {
    return service.search(token, body);
  }
}
