package com.loccoc.post_service;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableScheduling;

/**
 * Điểm khởi động của post-service - nơi duy nhất quản lý bài đăng, thư viện moment riêng tư, ảnh và
 * video trên S3.
 *
 * <p>{@code @EnableScheduling} bật các tác vụ chạy nền: {@code MediaWorker} (đánh chỉ mục, xóa file)
 * và {@code PostAccountEvents} (nghe sự kiện xóa tài khoản từ Kafka).
 */
@EnableScheduling
@SpringBootApplication
public class PostServiceApplication {

  public static void main(String[] args) {
    SpringApplication.run(PostServiceApplication.class, args);
  }
}
