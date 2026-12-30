package com.loccoc.post_service.service;

import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.service.FeedAudienceClient.Audience;

/** Quy tắc duy nhất trả lời câu hỏi "người này có được xem bài này không?". */
public final class PostAccess {

  private PostAccess() {}

  /** Xem được khi bài còn hoạt động, và là bài của mình hoặc bài công khai cho bạn bè. */
  public static boolean readable(Post post, Audience audience) {
    boolean mine = post.isOwnedBy(audience.viewerId());
    boolean sharedByFriend =
        Post.FRIENDS.equals(post.getVisibility())
            && audience.authors().containsKey(post.getOwnerId());
    return !post.isDeleted() && post.isActive() && (mine || sharedByFriend);
  }

  /** Báo "không tìm thấy" thay vì "không có quyền", để không làm lộ rằng bài có tồn tại. */
  public static void require(Post post, Audience audience) {
    if (!readable(post, audience)) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }
  }
}
