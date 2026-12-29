package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.service.MomentAiClient.CommentPrediction;

final class CommentModerationPolicy {
  private static final double CLEAN_THRESHOLD = 0.99;
  private static final double RESTRICTED_THRESHOLD = 0.90;

  private CommentModerationPolicy() {}

  record Decision(CommentDisplayLevel level, String reason) {}

  static Decision decide(CommentPrediction prediction) {
    if (prediction == null) return new Decision(null, "AI_UNAVAILABLE");
    if (prediction.truncated()) return new Decision(null, "TRUNCATED");
    double threshold = prediction.label() == CommentDisplayLevel.CLEAN ? CLEAN_THRESHOLD : RESTRICTED_THRESHOLD;
    if (prediction.confidence() < threshold) return new Decision(null, "LOW_CONFIDENCE");
    return new Decision(prediction.label(), null);
  }
}
