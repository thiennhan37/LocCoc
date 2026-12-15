package com.loccoc.payment.config;

import com.loccoc.payment.security.PaymentGatewayInterceptor;
import lombok.RequiredArgsConstructor;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

@Configuration
@RequiredArgsConstructor
public class WebMvcConfig implements WebMvcConfigurer {
    private final PaymentGatewayInterceptor paymentGatewayInterceptor;

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(paymentGatewayInterceptor)
                .addPathPatterns("/payments/**", "/subscriptions/**")
                .excludePathPatterns("/payments/webhook/payos");
    }
}
