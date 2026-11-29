package com.loccoc.post_service.dto;

import jakarta.validation.constraints.*;
import java.util.UUID;

public record VideoPostRequest(
    @NotNull UUID requestId,
    @NotNull UUID ownerId,
    @NotBlank @Size(max = 20_971_520) String videoBase64,
    @Size(max = 200) String caption) {}
