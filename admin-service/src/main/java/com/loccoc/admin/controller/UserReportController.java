package com.loccoc.admin.controller;

import com.loccoc.admin.exception.UnauthorizedException;
import com.loccoc.admin.model.dto.ApiResponse;
import com.loccoc.admin.model.dto.CreateReportRequest;
import com.loccoc.admin.model.dto.SystemReportResponse;
import com.loccoc.admin.service.SystemReportService;
import com.loccoc.admin.util.UuidUtils;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequiredArgsConstructor
public class UserReportController {

    private final SystemReportService reportService;

    @PostMapping("/reports")
    public ResponseEntity<ApiResponse<SystemReportResponse>> createReport(
            @RequestHeader(value = "x-user-id", required = false) String authenticatedUserId,
            @Valid @RequestBody CreateReportRequest request) {
        if (authenticatedUserId == null || authenticatedUserId.isBlank()) {
            throw new UnauthorizedException("Authenticated user identity is required");
        }

        String reporterId;
        try {
            reporterId = UuidUtils.requireUuid(authenticatedUserId, "x-user-id");
            if (!reporterId.equalsIgnoreCase(authenticatedUserId.trim())) {
                throw new IllegalArgumentException("x-user-id must use canonical UUID format");
            }
        } catch (IllegalArgumentException ex) {
            throw new UnauthorizedException("Invalid authenticated user identity");
        }

        SystemReportResponse created = reportService.createReport(reporterId, request);
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(created, "Report submitted successfully"));
    }
}
