package com.loccoc.post_service.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;
import java.util.UUID;

/**
 * Tạo bài từ một media đã có sẵn.
 *
 * @param ownerId người đăng; phải trùng với người trong token
 * @param mediaType 0 = ảnh, 1 = video
 */
public record CreatePostRequest(
    @NotNull UUID ownerId,
    @NotBlank @Size(max = 500) String mediaKey,
    @NotNull @Min(0) @Max(1) Integer mediaType,
    @Size(max = 500) String thumbKey,
    @Size(max = 200) String caption,
    @Positive Integer width,
    @Positive Integer height) {}
