package com.loccoc.post_service.repository;

import com.loccoc.post_service.entity.PostView;
import org.springframework.data.jpa.repository.JpaRepository;

public interface PostViewRepository extends JpaRepository<PostView, String> {}
