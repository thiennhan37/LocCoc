package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.service.MomentAiClient.CommentPrediction;
import com.loccoc.post_service.service.MomentAiClient.ModerationResult;
import com.loccoc.post_service.service.MomentAiClient.PredictionFailure;

final class CommentModerationPolicy {
  private static final double CLEAN_THRESHOLD = 0.80;
  private static final double OFFENSIVE_THRESHOLD = 0.72;
  private static final double HATE_THRESHOLD = 0.78;
  private static final double UNKNOWN_HATE_THRESHOLD = 0.10;

  private CommentModerationPolicy() {}

  record Decision(CommentDisplayLevel level, String reason) {}

  static Decision decide(ModerationResult result) {
    if (result instanceof PredictionFailure failure) return new Decision(null, failure.name());
    if (!(result instanceof CommentPrediction prediction)) return new Decision(null, "AI_UNAVAILABLE");
    if (prediction.truncated()) return new Decision(null, "TRUNCATED");
    double threshold = switch (prediction.label()) {
      case CLEAN -> CLEAN_THRESHOLD;
      case OFFENSIVE -> OFFENSIVE_THRESHOLD;
      case HATE -> HATE_THRESHOLD;
    };
    if (prediction.confidence() < threshold) {
      return new Decision(null, prediction.hateScore() < UNKNOWN_HATE_THRESHOLD
          ? "LOW_CONFIDENCE_CONFIRM" : "LOW_CONFIDENCE");
    }
    return switch (prediction.label()) {
      case CLEAN -> new Decision(CommentDisplayLevel.CLEAN, null);
      case OFFENSIVE -> new Decision(null, "OFFENSIVE_CONFIRM");
      case HATE -> new Decision(null, "HATE_BLOCKED");
    };
  }
}
