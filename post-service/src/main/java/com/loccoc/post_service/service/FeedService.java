package com.loccoc.post_service.service;

import com.loccoc.post_service.dto.FeedItem;
import com.loccoc.post_service.entity.CommentDisplayLevel;
import com.loccoc.post_service.entity.PostView;
import com.loccoc.post_service.repository.*;
import com.loccoc.post_service.exception.*;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.*;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.transaction.PlatformTransactionManager;

@Service
public class FeedService {
  public record Page(List<FeedItem> data, String nextCursor) {}
  private final FeedAudienceClient audienceClient;
  private final FeedRepository feed;
  private final PostCommentRepository comments;
  private final PostRepository posts;
  private final PostViewRepository views;
  private final TransactionTemplate transactions;
  public FeedService(FeedAudienceClient audienceClient, FeedRepository feed, PostRepository posts, PostViewRepository views,
      PostCommentRepository comments, PlatformTransactionManager manager) {
    this.audienceClient=audienceClient; this.feed=feed; this.posts=posts; this.views=views;
    this.comments=comments;
    transactions=new TransactionTemplate(manager);
  }
  public Page page(String token,int limit,String value,UUID ownerId) {
    if(limit<1 || limit>50) throw new AppException(ErrorCode.INVALID_PARAMETER);
    Instant now=Instant.now().truncatedTo(ChronoUnit.MILLIS);
    String cursorValue=value;
    if(ownerId!=null && value!=null) {
      String prefix=ownerId+":";
      if(!value.startsWith(prefix)) throw new AppException(ErrorCode.INVALID_PARAMETER);
      cursorValue=value.substring(prefix.length());
    }
    FeedCursor cursor=cursorValue==null ? null : FeedCursor.decode(cursorValue,now);
    var audience=audienceClient.resolve(token);
    if(ownerId!=null && !audience.authors().containsKey(ownerId)) throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
    Instant snapshot=cursor==null ? now : cursor.snapshot();
    var rows=ownerId==null ? feed.page(audience,snapshot,cursor,limit+1)
        : feed.authorPage(audience,ownerId,snapshot,cursor,limit+1);
    var data=List.copyOf(rows.subList(0,Math.min(limit,rows.size())));
    String next=null;
    if(rows.size()>limit) {
      var last=data.getLast(); next=new FeedCursor(snapshot,ownerId==null ? last.capturedAt() : last.createdAt(),last.id()).encode();
      if(ownerId!=null) next=ownerId+":"+next;
    }
    return new Page(withCommentCounts(data),next);
  }

  private List<FeedItem> withCommentCounts(List<FeedItem> data) {
    var postIds = data.stream().filter(FeedItem::canComment).map(FeedItem::id).toList();
    if (postIds.isEmpty()) return data;

    var totals = new HashMap<UUID, Long>();
    comments.countVisibleByPostIds(postIds, CommentDisplayLevel.EXPANDED_LEVELS)
        .forEach(count -> totals.put(count.getPostId(), count.getTotal()));
    return data.stream().map(post -> post.withCommentCount(totals.getOrDefault(post.id(), 0L))).toList();
  }
  public void seen(String token,UUID id) {
    var audience=audienceClient.resolve(token);
    transactions.executeWithoutResult(status->{
      var post=posts.lockById(id).orElseThrow(()->new AppException(ErrorCode.ROUTE_NOT_FOUND));
      if(!PostAccess.readable(post,audience)) throw new AppException(ErrorCode.ROUTE_NOT_FOUND);
      if(!views.existsById(PostView.key(audience.viewerId(),id))) views.save(new PostView(audience.viewerId(),id,Instant.now()));
    });
  }
}
