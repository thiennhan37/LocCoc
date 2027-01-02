package com.loccoc.post_service.service;

import java.nio.charset.StandardCharsets;
import org.apache.kafka.clients.producer.Producer;
import org.apache.kafka.clients.producer.ProducerRecord;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionPhase;
import org.springframework.transaction.event.TransactionalEventListener;
import tools.jackson.databind.json.JsonMapper;

@Component
@ConditionalOnProperty(name="post.events-enabled", matchIfMissing=true)
class PostEventPublisher {
  private static final org.slf4j.Logger LOG = LoggerFactory.getLogger(PostEventPublisher.class);
  private final Producer<String,String> producer;
  private final String topic;
  private final JsonMapper json = JsonMapper.builder().build();

  PostEventPublisher(Producer<String,String> producer, @Value("${post.events-topic:post.events}") String topic) {
    this.producer = producer;
    this.topic = topic;
  }

  @TransactionalEventListener(phase=TransactionPhase.AFTER_COMMIT)
  public void publish(PostCreated event) {
    // A broker outage must not turn a committed upload into a failed request.
    try {
      var record = new ProducerRecord<>(topic, event.ownerId().toString(), json.writeValueAsString(event));
      record.headers().add("eventType", "post.created".getBytes(StandardCharsets.UTF_8));
      producer.send(record, (metadata, failure) -> {
        if (failure != null) LOG.warn("Post hint delivery failed for event {}", event.eventId());
      });
    } catch (RuntimeException failure) {
      LOG.warn("Post hint could not be queued for event {}", event.eventId());
    }
  }
}
