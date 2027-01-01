package com.loccoc.api_gateway.dto;

/**
 * Kết quả một lần kiểm tra giới hạn.
 *
 * @param allowed request có được đi tiếp hay không
 * @param retryAfterSeconds số giây client nên chờ trước khi thử lại (chỉ có ý nghĩa khi bị chặn)
 */
public record RateLimitDecision(boolean allowed, long retryAfterSeconds) {}
