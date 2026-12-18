package com.loccoc.post_service.service;

import java.util.*;

public final class VisualSearch {
  private VisualSearch() {}
  private static final Map<String,String> ALIASES=Map.ofEntries(
    Map.entry("xe","vehicle"),Map.entry("phuong tien duong bo","vehicle"),Map.entry("xe dap","bicycle"),
    Map.entry("o to","car"),Map.entry("xe hoi","car"),Map.entry("dong vat","animal"),Map.entry("cho","dog"),
    Map.entry("meo","cat"),Map.entry("nguoi","person"),Map.entry("hoa","flower"),Map.entry("ca phe","coffee"));
  private static final Map<String,String> PARENTS=Map.ofEntries(Map.entry("bicycle","vehicle"),Map.entry("car","vehicle"),
    Map.entry("bus","vehicle"),Map.entry("motorcycle","vehicle"),Map.entry("dog","animal"),Map.entry("cat","animal"),
    Map.entry("man","person"),Map.entry("woman","person"),Map.entry("cyclist","person"),Map.entry("flower","plant"));

  public static double score(String query,VisualLabels labels) {
    if(query.isBlank()) return 0;
    String concept=ALIASES.get(MomentTextMatcher.normalize(query));
    double text=MomentTextMatcher.score(query,labels.description());
    if(concept==null) return text;
    if(labels.subjects().contains(concept) || labels.categories().contains(concept)
        || labels.subjects().stream().anyMatch(s->concept.equals(PARENTS.get(s)))) return 5;
    if(labels.objects().contains(concept)) return Math.max(1,text);
    return text;
  }
}
