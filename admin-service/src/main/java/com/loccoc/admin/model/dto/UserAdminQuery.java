package com.loccoc.admin.model.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.Data;

@Data
public class UserAdminQuery {

    @Min(0)
    private int page = 0;

    @Min(1)
    @Max(100)
    private int size = 20;

    @Size(max = 255)
    private String search;

    @Pattern(regexp = "(?i)USER|MODERATOR|ADMIN")
    private String role;

    @Pattern(regexp = "(?i)ACTIVE|BANNED|PENDING_VERIFICATION|INACTIVE")
    private String status;

    @Pattern(regexp = "(?i)[A-Z0-9_-]{2,50}")
    private String tierCode;
}
