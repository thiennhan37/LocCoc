package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.Post;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.stereotype.Component;
import tools.jackson.databind.json.JsonMapper;

/** Đổi {@link Post} thành JSON của API /moments. */
@Component
class MomentViews {

  private final JsonMapper json = JsonMapper.builder().build();

  /** Dùng LinkedHashMap để giữ thứ tự trường và cho phép giá trị null (Map.of không nhận null). */
  Map<String, Object> toView(Post post) {
    String tags = post.getTagsJson() == null ? "[]" : post.getTagsJson();
    String imagePath = post.isActive() ? "/moments/" + post.getId() + "/image" : null;

    var view = new LinkedHashMap<String, Object>();
    view.put("id", post.getId());
    view.put("caption", post.getCaption());
    view.put("mediaType", (int) post.getMediaType());
    view.put("durationMs", post.getDurationMs());
    view.put("mediaKey", post.getMediaKey());
    view.put("tags", json.readTree(tags));
    view.put("capturedAt", post.captured());
    view.put("albumId", post.getAlbumId());
    view.put("place", post.getPlace());
    view.put("state", post.getState());
    view.put("visibility", post.getVisibility());
    view.put("indexStatus", post.getIndexStatus());
    view.put("imagePath", imagePath);
    return view;
  }
}
