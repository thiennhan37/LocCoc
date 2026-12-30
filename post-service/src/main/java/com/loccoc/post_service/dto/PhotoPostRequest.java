package com.loccoc.post_service.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.UUID;

/**
 * Đăng một ảnh.
 *
 * @param requestId mã do client tạo, đồng thời là id của bài; gửi lại cùng mã sẽ không tạo bài trùng
 * @param ownerId người đăng; phải trùng với người trong token
 * @param imageBase64 ảnh PNG; 6990508 ký tự base64 tương ứng với ảnh 5 MB
 */
public record PhotoPostRequest(
    @NotNull UUID requestId,
    @NotNull UUID ownerId,
    @NotBlank @Size(max = 6990508) String imageBase64,
    @Size(max = 200) String caption) {}
