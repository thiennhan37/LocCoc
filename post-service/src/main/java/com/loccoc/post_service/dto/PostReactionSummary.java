package com.loccoc.post_service.dto;

import java.util.Map;

/**
 * Tổng hợp cảm xúc của một bài.
 *
 * @param counts emoji -> số lượt
 * @param myReaction emoji mà người xem đã thả, null nếu chưa thả
 */
public record PostReactionSummary(Map<String, Long> counts, String myReaction) {}
