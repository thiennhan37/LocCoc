package com.loccoc.post_service.controller;

import com.loccoc.post_service.service.FeedService;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Bảng tin: bài của bản thân và bạn bè. */
@RestController
@RequestMapping("/posts")
public class FeedController {

  private final FeedService service;

  public FeedController(FeedService service) {
    this.service = service;
  }

  /** Lấy một trang bảng tin; truyền {@code ownerId} để chỉ xem bài của một người. */
  @GetMapping("/feed")
  public ResponseEntity<FeedService.Page> page(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @RequestParam(defaultValue = "20") int limit,
      @RequestParam(required = false) String cursor,
      @RequestParam(required = false) UUID ownerId) {
    return ResponseEntity.ok()
        .cacheControl(CacheControl.noStore())
        .body(service.page(token, limit, cursor, ownerId));
  }

  /** Đánh dấu đã xem. */
  @PutMapping("/{id}/seen")
  @ResponseStatus(HttpStatus.NO_CONTENT)
  public void seen(
      @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String token,
      @PathVariable UUID id) {
    service.seen(token, id);
  }
}
