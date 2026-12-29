package com.loccoc.post_service;

import com.loccoc.post_service.entity.Post;
import com.loccoc.post_service.dto.*;
import com.loccoc.post_service.repository.*;
import com.loccoc.post_service.service.*;
import java.util.*;
import org.junit.jupiter.api.*;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.transaction.support.TransactionTemplate;
import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

@SpringBootTest(properties={"post.image-description-enabled=true","post.worker-enabled=false","post.search-description-weight=1",
  "post.search-min-fused-score=0.016393442622950824",
  "spring.datasource.url=jdbc:h2:mem:description;MODE=PostgreSQL","spring.jpa.hibernate.ddl-auto=create-drop"})
class ImageDescriptionTests {
  @Autowired ImageDescriptionRepository descriptions;
  @Autowired PostRepository posts;
  @Autowired MediaJobRepository jobs;
  @Autowired MediaJobs queue;
  @Autowired MediaWorker worker;
  @Autowired MomentTextSearch search;
  @Autowired MomentService moments;
  @Autowired TransactionTemplate tx;
  @MockitoBean MomentAiClient ai;
  @MockitoBean PhotoStorage storage;
  @MockitoBean UserIdentityClient identity;
  private final UUID owner=UUID.randomUUID(),id=UUID.randomUUID();
  private final VisualLabels bicycle=new VisualLabels("Một buổi chiều",List.of("bicycle"),List.of("wheel"),List.of());

  @BeforeEach void setup() throws Exception {
    jobs.deleteAll();descriptions.deleteAll();posts.deleteAll();
    var p=Post.create(id,new CreatePostRequest(owner,PhotoPostService.mediaKey(id),0,null,"hello",8,8));
    tx.executeWithoutResult(s->{posts.saveAndFlush(p);queue.enqueue(p,"index");});
    when(ai.enabled()).thenReturn(true);
    when(identity.resolve("Bearer fixture")).thenReturn(owner);
    when(storage.read(id)).thenReturn(PhotoPostApiTests.png(8));
  }
  @Test void classificationSurvivesRetryAndOnlyReturnsOwnedActiveAssets() {
    when(ai.describe(any(),any())).thenReturn(bicycle);
    assertThat(worker.runOne()).isTrue();assertThat(worker.runOne()).isTrue();
    tx.executeWithoutResult(s->queue.enqueue(posts.lockById(id).orElseThrow(),"index"));
    worker.runOne();worker.runOne();
    verify(ai,times(1)).describe(any(),any());
    for(String query:List.of("xe","xe dap")) {
      var q=new MomentSearch(query,10,null,null,null,null,false);
      assertThat(search.find(owner,q,true)).extracting(Post::asset).containsExactly(id);
      assertThat(search.find(UUID.randomUUID(),q,true)).isEmpty();
    }
    assertThat(VisualSearch.score("ô tô",bicycle)).isZero();
    assertThat(VisualSearch.score("đường phố không có xe",bicycle)).isZero();
    tx.executeWithoutResult(s->{var p=posts.lockById(id).orElseThrow();p.tombstone();queue.erase(p);});
    assertThat(descriptions.count()).isZero();
  }
  @Test void deletionDuringClassificationDiscardsLateResult() {
    when(ai.describe(any(),any())).thenAnswer(call->{
      tx.executeWithoutResult(s->{var p=posts.lockById(id).orElseThrow();p.tombstone();queue.erase(p);});
      return bicycle;
    });
    worker.runOne();worker.runOne();
    assertThat(descriptions.count()).isZero();
    assertThat(jobs.findByPostIdAndOperation(id,MediaJobs.DESCRIPTION).orElseThrow().isDone()).isTrue();
  }
  @Test void providerFailureLeavesSuccessfulIndexReady() {
    when(ai.describe(any(),any())).thenThrow(new IllegalStateException("timeout"));
    worker.runOne();worker.runOne();
    assertThat(posts.findById(id).orElseThrow().getIndexStatus()).isEqualTo("ready");
    assertThat(jobs.findByPostIdAndOperation(id,MediaJobs.DESCRIPTION).orElseThrow().getAttempts()).isOne();
    assertThat(descriptions.count()).isZero();
  }
  @Test void calibratedGateRequiresCurrentDescriptionAndSemanticAvailability() {
    when(ai.describe(any(),any())).thenReturn(bicycle);
    when(ai.search(any(),any())).thenReturn(List.of(new MomentAiClient.Hit(id,1,0.8)));
    var absent=new MomentSearch("rocket",10,null,null,null,null,false);
    worker.runOne();
    assertThat((List<?>)moments.search("Bearer fixture",absent).get("items")).hasSize(1);
    worker.runOne();
    assertThat((List<?>)moments.search("Bearer fixture",absent).get("items")).isEmpty();
    assertThat((List<?>)moments.search("Bearer fixture",new MomentSearch("xe",10,null,null,null,null,false)).get("items")).hasSize(1);
    when(ai.search(any(),any())).thenThrow(new IllegalStateException("offline"));
    assertThat((List<?>)moments.search("Bearer fixture",new MomentSearch("hello",10,null,null,null,null,false)).get("items")).hasSize(1);
  }
}
