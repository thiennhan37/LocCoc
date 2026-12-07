package com.loccoc.admin.controller;

import com.loccoc.admin.model.dto.ApiResponse;
import com.loccoc.admin.model.dto.CreateTierRequest;
import com.loccoc.admin.model.dto.TierResponse;
import com.loccoc.admin.model.dto.UpdateTierRequest;
import com.loccoc.admin.security.AdminPrincipal;
import com.loccoc.admin.service.TierAdminService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/admin/tiers")
@RequiredArgsConstructor
public class TierAdminController {

    private final TierAdminService tierAdminService;

    @GetMapping
    public ResponseEntity<ApiResponse<List<TierResponse>>> getAllTiers(
            @RequestParam(required = false) Boolean activeOnly) {
        return ResponseEntity.ok(ApiResponse.ok(tierAdminService.getAllTiers(activeOnly)));
    }

    @GetMapping("/{id}")
    public ResponseEntity<ApiResponse<TierResponse>> getTierById(@PathVariable Long id) {
        return ResponseEntity.ok(ApiResponse.ok(tierAdminService.getTierById(id)));
    }

    @PostMapping
    public ResponseEntity<ApiResponse<TierResponse>> createTier(
            AdminPrincipal principal,
            @Valid @RequestBody CreateTierRequest request) {
        TierResponse created = tierAdminService.createTier(principal, request);
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(created, "Tier created successfully"));
    }

    @PutMapping("/{id}")
    public ResponseEntity<ApiResponse<TierResponse>> updateTier(
            AdminPrincipal principal,
            @PathVariable Long id,
            @Valid @RequestBody UpdateTierRequest request) {
        TierResponse updated = tierAdminService.updateTier(principal, id, request);
        return ResponseEntity.ok(ApiResponse.ok(updated, "Tier updated successfully"));
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<ApiResponse<TierResponse>> deactivateTier(
            AdminPrincipal principal,
            @PathVariable Long id) {
        TierResponse deactivated = tierAdminService.deactivateTier(principal, id);
        return ResponseEntity.ok(ApiResponse.ok(deactivated, "Tier deactivated successfully"));
    }
}
