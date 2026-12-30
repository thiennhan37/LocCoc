package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.Post;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Service;

@Service
public class ObjectReranker {
  private static final int WINDOW = 50;
  private final MomentTextSearch textSearch;

  public ObjectReranker(MomentTextSearch textSearch) {
    this.textSearch = textSearch;
  }

  public List<Post> rank(String query, List<Post> ordered, Map<UUID, Double> scores) {
    if (ordered.size() < 2) return ordered;
    Set<String> required = ObjectQuery.parse(query);
    if (required.isEmpty()) return ordered;
    var result = new ArrayList<>(ordered);
    var window = result.subList(0, Math.min(WINDOW, result.size()));
    var labels = textSearch.labelsFor(window);
    var adjusted = new HashMap<UUID, Double>();
    // Fraction of a first-place RRF vote. Reward all-object matches more than
    // single mentions, while keeping the original retrieval score dominant.
    double bonus = (required.size() > 1 ? 0.45 : 0.20) / 61.0;
    for (var post : window) {
      UUID id = post.asset();
      double score = scores.get(id);
      if (confirms(required, post, labels.get(id))) score += bonus;
      adjusted.put(id, score);
    }
    window.sort(Comparator.comparingDouble((Post p) -> adjusted.get(p.asset())).reversed());
    return result;
  }

  private boolean confirms(Set<String> required, Post post, VisualLabels prediction) {
    var evidence = new HashSet<String>();
    if (prediction != null) {
      prediction.subjects().forEach(s -> evidence.add(ObjectQuery.label(s)));
      prediction.objects().forEach(s -> evidence.add(ObjectQuery.label(s)));
      evidence.addAll(prediction.categories());
      if (!evidence.containsAll(required)) evidence.addAll(ObjectQuery.parse(prediction.description()));
    }
    if (!evidence.containsAll(required)) evidence.addAll(ObjectQuery.parse(post.getCaption()));
    if (!evidence.containsAll(required) && !"[]".equals(post.getTagsJson())) {
      evidence.addAll(ObjectQuery.parse(post.getTagsJson()));
    }
    return evidence.containsAll(required);
  }
}
