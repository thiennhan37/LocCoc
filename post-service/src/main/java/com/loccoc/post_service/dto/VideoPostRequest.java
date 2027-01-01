package com.loccoc.post_service.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.UUID;

/**
 * Đăng một video ngắn.
 *
 * @param requestId mã do client tạo, đồng thời là id của bài; gửi lại cùng mã sẽ không tạo bài trùng
 * @param ownerId người đăng; phải trùng với người trong token
 * @param videoBase64 video MP4/MOV; 20971520 ký tự base64 tương ứng với video 15 MB
 */
public record VideoPostRequest(
    @NotNull UUID requestId,
    @NotNull UUID ownerId,
    @NotBlank @Size(max = 20_971_520) String videoBase64,
    @Size(max = 200) String caption) {}
