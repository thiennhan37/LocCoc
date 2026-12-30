package com.loccoc.post_service.entity;

import jakarta.persistence.*;
import java.util.UUID;
import lombok.Getter;

@Getter @Entity @Table(name="moment_image_descriptions",uniqueConstraints=@UniqueConstraint(columnNames={"asset_id","config_version"}))
public class ImageDescription {
  @Id private UUID id;
  @Column(name="asset_id",nullable=false) private UUID assetId;
  @Column(name="asset_version",nullable=false) private int assetVersion;
  @Column(name="config_version",nullable=false) private String configVersion;
  @Column(name="labels_json",nullable=false,length=6000) private String labelsJson;
  protected ImageDescription() {}
  public ImageDescription(Post post,String version,String json) {
    id=UUID.randomUUID();assetId=post.asset();assetVersion=post.getAssetVersion();configVersion=version;labelsJson=json;
  }
}
