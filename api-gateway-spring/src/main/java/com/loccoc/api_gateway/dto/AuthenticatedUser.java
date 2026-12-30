package com.loccoc.api_gateway.dto;

/** Danh tính người dùng đã được auth-service xác nhận. */
public record AuthenticatedUser(String userId, String role) {}
