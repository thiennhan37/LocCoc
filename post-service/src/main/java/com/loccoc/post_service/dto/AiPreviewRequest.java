package com.loccoc.post_service.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import java.util.UUID;

/**
 * Yêu cầu chỉnh ảnh bằng AI.
 *
 * @param requestId mã do client tạo; mỗi mã chỉ dùng được một lần vì mỗi lần gọi AI đều tốn phí
 * @param imageBase64 ảnh PNG; 6990508 ký tự base64 tương ứng với ảnh 5 MB
 * @param filterId kiểu chỉnh sửa
 */
public record AiPreviewRequest(
    @NotNull UUID requestId,
    @NotBlank @Size(max = 6990508) String imageBase64,
    @NotNull
        @Pattern(
            regexp =
                "handwritten_diary|subject_sticker|film_vintage|anime_illustration"
                    + "|watercolor_painting|cinematic_night")
        String filterId) {}
