package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.MomentSearch;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.repository.MomentRepository;
import com.loccoc.post_service.repository.ImageDescriptionRepository;
import tools.jackson.databind.json.JsonMapper;
import java.util.*;
import org.springframework.stereotype.Service;

@Service
public class MomentTextSearch {
  private final MomentRepository gallery;
  private final ImageDescriptionRepository descriptions;
  private final JsonMapper json=JsonMapper.builder().build();
  public MomentTextSearch(MomentRepository gallery,ImageDescriptionRepository descriptions) { this.gallery=gallery;this.descriptions=descriptions; }
  private record Match(Post post,double score) {}
  Map<UUID,VisualLabels> labelsFor(List<Post> posts) {
    if (posts.isEmpty()) return Map.of();
    var versions = new HashMap<UUID,Integer>();
    for (var post : posts) versions.put(post.asset(), post.getAssetVersion());
    var labels = new HashMap<UUID,VisualLabels>();
    for (var row : descriptions.findByAssetIdInAndConfigVersion(versions.keySet(), "v1")) {
      if (Objects.equals(versions.get(row.getAssetId()), row.getAssetVersion())) {
        try {
          var parsed = json.readValue(row.getLabelsJson(), VisualLabels.class);
          if (parsed != null) labels.put(row.getAssetId(), parsed);
        } catch (tools.jackson.core.JacksonException ignored) {
          // A malformed historical prediction must not hide a valid search result.
        }
      }
    }
    return labels;
  }
  public Set<UUID> described(List<Post> posts) {
    var versions=new HashMap<UUID,Integer>();
    for(var post:posts) versions.put(post.asset(),post.getAssetVersion());
    var ids=new HashSet<UUID>();
    if(!versions.isEmpty()) for(var d:descriptions.findByAssetIdInAndConfigVersion(versions.keySet(),"v1"))
      if(Objects.equals(versions.get(d.getAssetId()),d.getAssetVersion())) ids.add(d.getAssetId());
    return ids;
  }
  public List<Post> find(UUID owner,MomentSearch query) { return find(owner,query,false); }
  public List<Post> find(UUID owner,MomentSearch query,boolean visual) {
    var order=Comparator.comparingDouble(Match::score).reversed()
      .thenComparing(m->m.post().captured(),Comparator.reverseOrder())
      .thenComparing(m->m.post().getId(),Comparator.reverseOrder());
    var best=new PriorityQueue<Match>(order.reversed());
    for(int offset=0;;offset+=200) {
      var page=gallery.textPage(owner,query,offset);
      Map<UUID,VisualLabels> labels = visual ? labelsFor(page) : Map.of();
      for(var post:page) {
        if(visual && !labels.containsKey(post.asset())) continue;
        double score=visual?VisualSearch.score(query.query(),labels.get(post.asset())):Math.max(MomentTextMatcher.score(query.query(),post.getCaption()),
          Math.max(MomentTextMatcher.score(query.query(),post.getTagsJson()),MomentTextMatcher.score(query.query(),post.getPlace())));
        if(score>0) {
          best.add(new Match(post,score));if(best.size()>200) best.poll();
        }
      }
      if(page.size()<200) break;
    }
    return best.stream().sorted(order).map(Match::post).toList();
  }
}
