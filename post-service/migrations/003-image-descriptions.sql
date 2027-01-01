CREATE TABLE IF NOT EXISTS moment_image_descriptions (
 id UUID PRIMARY KEY, asset_id UUID NOT NULL, asset_version INTEGER NOT NULL,
 config_version VARCHAR(255) NOT NULL, labels_json VARCHAR(6000) NOT NULL,
 UNIQUE(asset_id,config_version)
);
