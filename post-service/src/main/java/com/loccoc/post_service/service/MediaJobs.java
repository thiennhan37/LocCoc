package com.loccoc.post_service.service;
import com.loccoc.post_service.entity.*;
import com.loccoc.post_service.repository.MediaJobRepository;
import com.loccoc.post_service.repository.ImageDescriptionRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
@Service
public class MediaJobs {
  private final MediaJobRepository jobs;
  private final ImageDescriptionRepository descriptions;
  private final boolean describe;
  public static final String DESCRIPTION="describe_image_v1";
  public MediaJobs(MediaJobRepository jobs,ImageDescriptionRepository descriptions,@Value("${post.image-description-enabled:false}") boolean describe) {
    this.jobs=jobs;this.descriptions=descriptions;this.describe=describe;
  }
  // Call only inside the transaction holding the owning Post row lock.
  public void enqueue(Post post,String operation) {
    if(describe && operation.equals("index") && !descriptions.existsByAssetIdAndConfigVersion(post.asset(),"v1")
        && jobs.findByPostIdAndOperation(post.getId(),DESCRIPTION).isEmpty())
      jobs.save(new MediaJob(post.getId(),DESCRIPTION));
    var job=jobs.findByPostIdAndOperation(post.getId(),operation).orElseGet(()->new MediaJob(post.getId(),operation));
    if(operation.equals("index") && job.getLeaseUntil()!=null && job.getLeaseUntil().isAfter(java.time.Instant.now())) return;
    job.reset(); jobs.save(job);
  }
  public void erase(Post post) { descriptions.deleteByAssetId(post.asset());enqueue(post,"object_cleanup");enqueue(post,"delete"); }
}
