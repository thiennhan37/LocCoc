package com.loccoc.admin.controller;

import com.loccoc.admin.model.dto.ApiResponse;
import com.loccoc.admin.model.dto.OverrideTierRequest;
import com.loccoc.admin.model.dto.UserAdminQuery;
import com.loccoc.admin.model.dto.UserAdminResponse;
import com.loccoc.admin.model.dto.UserSubscriptionResponse;
import com.loccoc.admin.security.AdminPrincipal;
import com.loccoc.admin.service.UserAdminService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Page;
import org.springframework.http.HttpHeaders;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/admin/users")
@RequiredArgsConstructor
public class UserAdminController {

    private final UserAdminService userAdminService;

    @GetMapping
    public ResponseEntity<ApiResponse<Page<UserAdminResponse>>> listUsers(
            @Valid @ModelAttribute UserAdminQuery query,
            @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String authorization) {
        return ResponseEntity.ok(ApiResponse.ok(userAdminService.listUsers(query, authorization)));
    }

    @GetMapping("/{userId}/subscriptions")
    public ResponseEntity<ApiResponse<List<UserSubscriptionResponse>>> getUserSubscriptions(@PathVariable String userId) {
        return ResponseEntity.ok(ApiResponse.ok(userAdminService.getUserSubscriptions(userId)));
    }

    @PostMapping("/{userId}/override-tier")
    public ResponseEntity<ApiResponse<UserSubscriptionResponse>> overrideUserTier(
            AdminPrincipal principal,
            @PathVariable String userId,
            @Valid @RequestBody OverrideTierRequest request) {
        UserSubscriptionResponse updated = userAdminService.overrideUserTier(principal, userId, request);
        return ResponseEntity.ok(ApiResponse.ok(updated, "User subscription overridden successfully"));
    }
}
