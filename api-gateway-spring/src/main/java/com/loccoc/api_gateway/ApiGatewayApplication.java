package com.loccoc.api_gateway;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/**
 * Điểm khởi động của API Gateway - cửa ngõ duy nhất mà Mobile/Web gọi vào.
 *
 * <p>Một request đi qua gateway theo thứ tự:
 *
 * <ol>
 *   <li>{@code RequestContextFilter}: gắn request id, security header, chặn đường dẫn mập mờ.
 *   <li>{@code RateLimitService}: giới hạn số request theo IP (lưu trên Redis).
 *   <li>{@code AccountAuthorityService}: hỏi auth-service xem token có hợp lệ không.
 *   <li>{@code ProxyService}: chuyển tiếp request tới service đích và trả kết quả về.
 * </ol>
 */
@SpringBootApplication
public class ApiGatewayApplication {

  public static void main(String[] args) {
    SpringApplication.run(ApiGatewayApplication.class, args);
  }
}
