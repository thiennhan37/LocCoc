package com.loccoc.post_service.dto;

import java.util.UUID;

/** Thông tin tối thiểu về một bài đăng để chat-service hiển thị trong tin nhắn trả lời. */
public record ChatPostReference(UUID postId, UUID ownerId, String mediaKey) {}
