package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.CreatePostRequest;
import com.loccoc.post_service.dto.PostResponse;
import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.exception.AppException;
import com.loccoc.post_service.exception.ErrorCode;
import com.loccoc.post_service.repository.PostRepository;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Tạo bài từ media có sẵn và xóa bài. Việc đăng kèm file nằm ở {@link PhotoPostService}. */
@Service
public class PostService {

  private final PostRepository repository;
  private final UserIdentityClient identity;
  private final MediaJobs jobs;
  private final PostAccounts accounts;

  public PostService(
      PostRepository repository,
      UserIdentityClient identity,
      MediaJobs jobs,
      PostAccounts accounts) {
    this.repository = repository;
    this.identity = identity;
    this.jobs = jobs;
    this.accounts = accounts;
  }

  @Transactional
  public PostResponse create(CreatePostRequest request, String token) {
    UUID owner = identity.resolve(token);
    if (!owner.equals(request.ownerId())) {
      throw new AppException(ErrorCode.ACCESS_DENIED);
    }
    accounts.ensure(owner);
    accounts.reserve(owner);
    return PostResponse.from(repository.save(Post.create(request)));
  }

  /**
   * Xóa mềm; gọi lại với bài đã xóa vẫn được coi là thành công.
   *
   * @param claimedOwner tham số cũ mà client có thể còn gửi; nếu có thì phải khớp với token
   */
  @Transactional
  public void delete(UUID id, UUID claimedOwner, String token) {
    UUID owner = identity.resolve(token);
    if (claimedOwner != null && !owner.equals(claimedOwner)) {
      throw new AppException(ErrorCode.ACCESS_DENIED);
    }
    Post post =
        repository.lockById(id).orElseThrow(() -> new AppException(ErrorCode.ROUTE_NOT_FOUND));
    if (!post.isOwnedBy(owner)) {
      throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    }
    if (!post.isDeleted()) {
      post.tombstone();
      jobs.erase(post);
    }
  }
}
