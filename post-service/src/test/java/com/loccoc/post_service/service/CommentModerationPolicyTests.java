package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.service.CommentModerationPolicy.Decision;
import com.loccoc.post_service.service.MomentAiClient.CommentPrediction;
import com.loccoc.post_service.service.MomentAiClient.PredictionFailure;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.EnumSource;
import tools.jackson.databind.json.JsonMapper;

import static org.assertj.core.api.Assertions.assertThat;

class CommentModerationPolicyTests {
  @Test void malformedScoresAndLabelsDoNotBecomeDecisions() {
    var response = JsonMapper.builder().build().createObjectNode()
        .put("model_version", "loccoc-hsd-v1.2@visobert-v12-colab-10e-01-epoch-02")
        .put("label", "CLEAN").put("truncated", false);
    var scores = response.putObject("probabilities").put("CLEAN", 0.999).put("OFFENSIVE", 0.001).put("HATE", 0);
    assertThat(MomentAiClient.validatePrediction(response)).isInstanceOf(CommentPrediction.class);
    assertThat(MomentAiClient.validatePrediction(response.put("label", "HATE"))).isEqualTo(PredictionFailure.INVALID_PREDICTION);
    response.put("label", "CLEAN");
    scores.put("HATE", 0.000002);
    assertThat(MomentAiClient.validatePrediction(response)).isEqualTo(PredictionFailure.INVALID_PREDICTION);
    scores.put("CLEAN", 1.001).put("HATE", -0.002);
    assertThat(MomentAiClient.validatePrediction(response)).isEqualTo(PredictionFailure.INVALID_PREDICTION);
    scores.put("CLEAN", Double.NaN).put("HATE", 0);
    assertThat(MomentAiClient.validatePrediction(response)).isEqualTo(PredictionFailure.INVALID_PREDICTION);
    scores.put("CLEAN", "0.999");
    assertThat(MomentAiClient.validatePrediction(response)).isEqualTo(PredictionFailure.INVALID_PREDICTION);
    scores.put("CLEAN", 0.999).remove("HATE");
    assertThat(MomentAiClient.validatePrediction(response)).isEqualTo(PredictionFailure.INVALID_PREDICTION);
    scores.put("HATE", 0);
    assertThat(MomentAiClient.validatePrediction(response.put("truncated", "false")))
        .isEqualTo(PredictionFailure.INVALID_PREDICTION);
  }

  @ParameterizedTest
  @EnumSource(CommentDisplayLevel.class)
  void thresholdsAreInclusiveAtFullPrecisionAndTruncationTakesPriority(CommentDisplayLevel level) {
    double threshold = switch (level) {
      case CLEAN -> 0.80;
      case OFFENSIVE -> 0.72;
      case HATE -> 0.78;
    };
    var accepted = switch (level) {
      case CLEAN -> new Decision(CommentDisplayLevel.CLEAN, null);
      case OFFENSIVE -> new Decision(null, "OFFENSIVE_CONFIRM");
      case HATE -> new Decision(null, "HATE_BLOCKED");
    };
    assertThat(decide(level, Math.nextDown(threshold), false)).isEqualTo(new Decision(null, "LOW_CONFIDENCE"));
    assertThat(decide(level, threshold, false)).isEqualTo(accepted);
    assertThat(decide(level, Math.nextUp(threshold), false)).isEqualTo(accepted);
    assertThat(decide(level, 1, true)).isEqualTo(new Decision(null, "TRUNCATED"));
    assertThat(decide(level, Math.nextDown(threshold), true)).isEqualTo(new Decision(null, "TRUNCATED"));
  }

  @Test void onlyUncertainPredictionsStrictlyBelowPointTenCanBeConfirmed() {
    assertThat(CommentModerationPolicy.decide(new CommentPrediction(
        CommentDisplayLevel.CLEAN, .75, Math.nextDown(.10), false, "{}")))
        .isEqualTo(new Decision(null, "LOW_CONFIDENCE_CONFIRM"));
    assertThat(CommentModerationPolicy.decide(new CommentPrediction(
        CommentDisplayLevel.CLEAN, .75, .10, false, "{}")))
        .isEqualTo(new Decision(null, "LOW_CONFIDENCE"));
  }

  private Decision decide(CommentDisplayLevel level, double score, boolean truncated) {
    return CommentModerationPolicy.decide(new CommentPrediction(level, score, .12, truncated, "{}"));
  }
}
