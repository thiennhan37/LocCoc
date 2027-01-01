package com.loccoc.api_gateway.configuration;

import java.net.http.HttpClient;
import java.time.Duration;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledThreadPoolExecutor;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.CorsRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/** Khai báo các bean dùng chung (HTTP client, bộ hẹn giờ) và cấu hình CORS. */
@Configuration
@EnableConfigurationProperties(GatewayProperties.class)
public class WebConfiguration implements WebMvcConfigurer {

  private final GatewayProperties properties;

  public WebConfiguration(GatewayProperties properties) {
    this.properties = properties;
  }

  /** Bộ hẹn giờ dùng để ngắt những phản hồi mà service đích trả về quá chậm. */
  @Bean(destroyMethod = "shutdownNow")
  ScheduledExecutorService responseDeadlineScheduler() {
    var executor = new ScheduledThreadPoolExecutor(1);
    // Gỡ hẹn giờ khỏi hàng đợi ngay khi hủy; nếu không, chúng tồn đọng trong RAM tới khi đến hạn.
    executor.setRemoveOnCancelPolicy(true);
    return executor;
  }

  /** HTTP client dùng chung để gọi tới các service phía sau. */
  @Bean
  HttpClient upstreamClient() {
    return HttpClient.newBuilder()
        // Engine.IO của chat-service đóng kết nối khi client thử nâng cấp lên HTTP/2 (h2c).
        .version(HttpClient.Version.HTTP_1_1)
        .connectTimeout(Duration.ofMillis(properties.connectTimeoutMs()))
        // Không tự đi theo redirect: để client nhận nguyên phản hồi và tự quyết định.
        .followRedirects(HttpClient.Redirect.NEVER)
        .build();
  }

  @Override
  public void addCorsMappings(CorsRegistry registry) {
    registry
        .addMapping("/**")
        .allowedOrigins(properties.corsOrigins())
        .allowedMethods("GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS")
        .allowedHeaders("*")
        .exposedHeaders("x-request-id", "Retry-After")
        .allowCredentials(true);
  }
}
