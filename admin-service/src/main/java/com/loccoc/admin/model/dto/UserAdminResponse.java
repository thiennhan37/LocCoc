package com.loccoc.admin.model.dto;

import lombok.Builder;
import lombok.Data;

import java.math.BigDecimal;
import java.time.Instant;

@Data
@Builder
public class UserAdminResponse {
    private String id;
    private String email;
    private String fullName;
    private String username;
    private String phoneNumber;
    private String role;
    private String status;
    private String currentTierCode;
    private String currentTierName;
    private Long friendsCount;
    private Long momentsCount;
    private Long widgetsCount;
    private BigDecimal totalSpent;
    private Instant createdAt;
    private Instant lastActiveAt;
    private String avatarUrl;
}
