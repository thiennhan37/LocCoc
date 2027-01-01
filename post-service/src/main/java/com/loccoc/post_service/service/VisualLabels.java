package com.loccoc.post_service.service;

import java.util.*;

public record VisualLabels(String description,List<String> subjects,List<String> objects,List<String> categories) {
  private static final Set<String> GROUPS=Set.of("person","vehicle","animal","food","plant","landscape","other");
  public VisualLabels {
    if(description==null || description.isBlank() || description.length()>400) throw new IllegalArgumentException("Invalid description");
    subjects=labels(subjects,6);
    objects=labels(objects,12);
    categories=labels(categories,7);
    if(!GROUPS.containsAll(categories)) throw new IllegalArgumentException("Unknown category");
  }
  private static List<String> labels(List<String> input,int limit) {
    if(input==null || input.size()>limit || input.stream().anyMatch(s->s==null || s.isBlank() || s.length()>48))
      throw new IllegalArgumentException("Invalid labels");
    return input.stream().map(s->s.trim().toLowerCase(Locale.ROOT)).distinct().toList();
  }
}
