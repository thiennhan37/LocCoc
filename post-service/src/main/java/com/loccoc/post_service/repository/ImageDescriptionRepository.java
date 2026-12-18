package com.loccoc.post_service.repository;

import com.loccoc.post_service.entity.ImageDescription;
import java.util.*;
import org.springframework.data.jpa.repository.JpaRepository;

public interface ImageDescriptionRepository extends JpaRepository<ImageDescription,UUID> {
  boolean existsByAssetIdAndConfigVersion(UUID asset,String version);
  List<ImageDescription> findByAssetIdInAndConfigVersion(Collection<UUID> assets,String version);
  void deleteByAssetId(UUID asset);
}
