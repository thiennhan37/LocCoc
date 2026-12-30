package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.ChatPostReference;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.PostRepository;
import java.util.UUID;
import java.util.regex.Pattern;
import org.springframework.stereotype.Service;

/** Kiểm tra người dùng có được trả lời một bài qua tin nhắn không, và trả về thông tin bài đó. */
@Service
public class PostChatReferenceService {

  /** Chỉ nhận media do post-service quản lý: /posts/media/{uuid}. */
  private static final Pattern MEDIA_KEY =
      Pattern.compile("^/posts/media/[a-fA-F0-9]{8}(-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$");

  private final PostRepository posts;
  private final FeedAudienceClient audienceClient;

  public PostChatReferenceService(PostRepository posts, FeedAudienceClient audienceClient) {
    this.posts = posts;
    this.audienceClient = audienceClient;
  }

  public ChatPostReference get(String token, UUID id) {
    var audience = audienceClient.resolve(token);
    Post post =
        posts.findById(id).orElseThrow(() -> new AppException(ErrorCode.ROUTE_NOT_FOUND));
    // Dùng chung quy tắc xem bài, để moment riêng tư và bản nháp không lộ ra qua đường nhắn tin.
    PostAccess.require(post, audience);
    if (!MEDIA_KEY.matcher(post.getMediaKey()).matches()) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }
    // Không thể tự nhắn tin trả lời bài của chính mình.
    if (post.isOwnedBy(audience.viewerId())) {
      throw new AppException(ErrorCode.ACCESS_DENIED);
    }
    return new ChatPostReference(post.getId(), post.getOwnerId(), post.getMediaKey());
  }
}
