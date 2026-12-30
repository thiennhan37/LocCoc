package com.loccoc.post_service.configuration;

import com.loccoc.post_service.service.LegacyMomentImport;
import java.io.IOException;
import java.net.URI;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.time.Duration;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.context.annotation.Profile;
import org.springframework.core.env.Environment;
import org.springframework.stereotype.Component;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.S3Configuration;
import software.amazon.awssdk.services.s3.model.GetObjectRequest;

/**
 * Công cụ chạy một lần để chuyển dữ liệu từ hệ thống Moments cũ sang post-service.
 *
 * <p>Chỉ hoạt động với profile {@code moment-import} và tự tắt ứng dụng khi xong. Mặc định chỉ chạy
 * thử; phải đặt {@code post.import.apply=true} thì mới ghi dữ liệu thật.
 */
@Component
@Profile("moment-import")
public class LegacyImportRunner implements ApplicationRunner {

  private static final int MAX_LEGACY_IMAGE_BYTES = 2 * 1024 * 1024;

  private final LegacyMomentImport importer;
  private final Environment env;
  private final ConfigurableApplicationContext context;

  public LegacyImportRunner(
      LegacyMomentImport importer, Environment env, ConfigurableApplicationContext context) {
    this.importer = importer;
    this.env = env;
    this.context = context;
  }

  @Override
  public void run(ApplicationArguments args) throws Exception {
    String sourceUrl = env.getRequiredProperty("MOMENT_IMPORT_DB_URL");
    if (sourceUrl.equals(env.getProperty("spring.datasource.url"))) {
      throw new IllegalArgumentException("Source and destination databases must differ");
    }
    String bucket = env.getRequiredProperty("MOMENT_IMPORT_S3_BUCKET");
    if (bucket.equals(env.getProperty("post.s3.bucket", "loccoc-posts"))) {
      throw new IllegalArgumentException("Source and destination buckets must differ");
    }

    try (S3Client s3 = sourceS3Client();
        Connection source = sourceConnection(sourceUrl)) {
      boolean apply = env.getProperty("post.import.apply", Boolean.class, false);
      var result = importer.run(source, key -> readLegacyImage(s3, bucket, key), apply);
      System.out.printf(
          "Legacy import apply=%s checked=%d copied=%d identical=%d%n",
          apply, result.checked(), result.copied(), result.identical());
    } finally {
      context.close();
    }
  }

  private Connection sourceConnection(String url) throws SQLException {
    return DriverManager.getConnection(
        url,
        env.getRequiredProperty("MOMENT_IMPORT_DB_USER"),
        env.getRequiredProperty("MOMENT_IMPORT_DB_PASSWORD"));
  }

  private S3Client sourceS3Client() {
    URI endpoint =
        S3Endpoints.parse(
            env.getRequiredProperty("MOMENT_IMPORT_S3_ENDPOINT"), "Invalid source S3 origin");
    var credentials =
        AwsBasicCredentials.create(
            env.getRequiredProperty("MOMENT_IMPORT_S3_ACCESS_KEY"),
            env.getRequiredProperty("MOMENT_IMPORT_S3_SECRET_KEY"));
    return S3Client.builder()
        .endpointOverride(endpoint)
        .region(Region.of(env.getProperty("MOMENT_IMPORT_S3_REGION", "us-east-1")))
        .serviceConfiguration(S3Configuration.builder().pathStyleAccessEnabled(true).build())
        .overrideConfiguration(
            config ->
                config
                    .apiCallTimeout(Duration.ofSeconds(15))
                    .retryPolicy(retry -> retry.numRetries(0)))
        .credentialsProvider(StaticCredentialsProvider.create(credentials))
        .build();
  }

  private byte[] readLegacyImage(S3Client s3, String bucket, String key) {
    if (key == null || !key.startsWith("moments/")) {
      throw new IllegalArgumentException("Invalid legacy object key");
    }
    var request = GetObjectRequest.builder().bucket(bucket).key(key).build();
    try (var stream = s3.getObject(request)) {
      byte[] raw = stream.readNBytes(MAX_LEGACY_IMAGE_BYTES + 1);
      if (raw.length > MAX_LEGACY_IMAGE_BYTES) {
        stream.abort();
        throw new IllegalStateException("Legacy image too large");
      }
      return raw;
    } catch (IOException e) {
      throw new IllegalStateException("Cannot read legacy object");
    }
  }
}
