package com.loccoc.post_service.configuration;

import com.loccoc.post_service.service.LegacyPhotoReader;
import com.loccoc.post_service.service.PhotoStorage;
import com.loccoc.post_service.service.S3PhotoStorage;
import java.time.Duration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.AwsCredentialsProvider;
import software.amazon.awssdk.auth.credentials.DefaultCredentialsProvider;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.core.checksums.RequestChecksumCalculation;
import software.amazon.awssdk.core.checksums.ResponseChecksumValidation;
import software.amazon.awssdk.http.urlconnection.UrlConnectionHttpClient;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.S3Configuration;

/** Tạo kết nối tới kho lưu ảnh/video: SeaweedFS khi chạy local, AWS S3 khi triển khai thật. */
@Configuration
public class PhotoStorageConfiguration {

  @Bean(destroyMethod = "close")
  S3Client postS3Client(Environment env) {
    var builder =
        S3Client.builder()
            .region(Region.of(env.getProperty("post.s3.region", "us-east-1")))
            .serviceConfiguration(
                S3Configuration.builder()
                    .pathStyleAccessEnabled(
                        env.getProperty("post.s3.path-style", Boolean.class, true))
                    .chunkedEncodingEnabled(false)
                    .build())
            // Chỉ dùng checksum khi bắt buộc, vì kho tương thích S3 có thể chưa hỗ trợ kiểu mới.
            .requestChecksumCalculation(RequestChecksumCalculation.WHEN_REQUIRED)
            .responseChecksumValidation(ResponseChecksumValidation.WHEN_REQUIRED)
            .httpClientBuilder(
                UrlConnectionHttpClient.builder()
                    .connectionTimeout(Duration.ofSeconds(3))
                    .socketTimeout(Duration.ofSeconds(10)))
            // SDK không tự thử lại; việc thử lại do client hoặc MediaWorker đảm nhận.
            .overrideConfiguration(
                config ->
                    config
                        .apiCallTimeout(Duration.ofSeconds(15))
                        .apiCallAttemptTimeout(Duration.ofSeconds(10))
                        .retryPolicy(retry -> retry.numRetries(0)));

    // Để trống endpoint thì SDK dùng địa chỉ AWS S3 mặc định.
    String endpoint = env.getProperty("post.s3.endpoint", "");
    if (!endpoint.isBlank()) {
      builder.endpointOverride(S3Endpoints.parse(endpoint, "Invalid post S3 endpoint"));
    }
    return builder.credentialsProvider(credentials(env)).build();
  }

  @Bean
  PhotoStorage photoStorage(S3Client postS3Client, Environment env) {
    var legacyReader =
        new LegacyPhotoReader(
            env.getProperty("post.media-dir", ""),
            env.getProperty("post.legacy-read-enabled", Boolean.class, false));
    return new S3PhotoStorage(
        postS3Client, env.getProperty("post.s3.bucket", "loccoc-posts"), legacyReader);
  }

  /** Dùng khóa trong cấu hình nếu có, ngược lại để AWS SDK tự tìm (IAM role, biến môi trường...). */
  private static AwsCredentialsProvider credentials(Environment env) {
    String accessKey = env.getProperty("post.s3.access-key", "");
    String secretKey = env.getProperty("post.s3.secret-key", "");
    if (accessKey.isBlank() != secretKey.isBlank()) {
      throw new IllegalArgumentException("Both post S3 credentials must be configured together");
    }
    return accessKey.isBlank()
        ? DefaultCredentialsProvider.builder().build()
        : StaticCredentialsProvider.create(AwsBasicCredentials.create(accessKey, secretKey));
  }
}
