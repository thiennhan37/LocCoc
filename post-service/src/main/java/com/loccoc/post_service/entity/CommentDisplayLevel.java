package com.loccoc.post_service.entity;

import java.util.Set;

public enum CommentDisplayLevel {
  CLEAN, OFFENSIVE, HATE;

  public static final Set<CommentDisplayLevel> EXPANDED_LEVELS = Set.of(CLEAN, OFFENSIVE);
}
