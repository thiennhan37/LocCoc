package com.loccoc.admin.service;

import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.*;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.client.*;

@Service
public class CommentReviewClient {
    public record Decision(int version, String status, String displayLevel) {}
    private final RestClient post;

    public CommentReviewClient(@Value("${POST_SERVICE_URL:http://127.0.0.1:8089}") String url) {
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(2000);
        factory.setReadTimeout(6000);
        post = RestClient.builder().baseUrl(url).requestFactory(factory).build();
    }
    public ResponseEntity<String> queue(String token) {
        return forward(post.get().uri("/internal/comment-reviews"), token);
    }
    public ResponseEntity<String> decide(String token, UUID postId, UUID id, Decision decision) {
        return forward(post.post().uri("/internal/comment-reviews/{postId}/{id}", postId, id)
            .contentType(MediaType.APPLICATION_JSON).body(decision), token);
    }
    private ResponseEntity<String> forward(RestClient.RequestHeadersSpec<?> request, String token) {
        try {
            var upstream = request.header("Authorization", token).retrieve().toEntity(String.class);
            return ResponseEntity.status(upstream.getStatusCode()).cacheControl(CacheControl.noStore())
                .contentType(MediaType.APPLICATION_JSON).body(upstream.getBody());
        } catch (RestClientResponseException ex) {
            return ResponseEntity.status(ex.getStatusCode()).cacheControl(CacheControl.noStore()).build();
        } catch (RestClientException ex) {
            return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE).build();
        }
    }
}
