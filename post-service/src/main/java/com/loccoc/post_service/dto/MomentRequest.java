package com.loccoc.post_service.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

/** Thông tin mô tả khi tạo moment; ảnh được gửi riêng ở bước sau. Mọi trường đều có thể bỏ trống. */
public record MomentRequest(
    @Size(max = 1000) String caption,
    @Size(max = 20) List<@NotNull @Size(max = 50) String> tags,
    Instant capturedAt,
    UUID albumId,
    @Size(max = 120) String place) {}
