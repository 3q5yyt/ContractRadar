package com.contractradar.config;

import com.contractradar.auth.ClientJwtInterceptor;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.CorsRegistry;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

@Configuration
public class WebConfig implements WebMvcConfigurer {

    private final JwtInterceptor jwtInterceptor;
    private final ClientJwtInterceptor clientJwtInterceptor;

    public WebConfig(JwtInterceptor jwtInterceptor, ClientJwtInterceptor clientJwtInterceptor) {
        this.jwtInterceptor = jwtInterceptor;
        this.clientJwtInterceptor = clientJwtInterceptor;
    }

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(jwtInterceptor)
                .addPathPatterns("/api/admin/**")
                .excludePathPatterns("/api/admin/auth/login");

        registry.addInterceptor(clientJwtInterceptor)
                .addPathPatterns("/api/client/auth/me", "/api/client/profile", "/api/client/password",
                        "/api/client/account/delete",
                        "/api/client/analyses", "/api/client/analyses/**", "/api/client/feedback",
                        "/api/client/analysis-context",
                        "/api/client/ai/**", "/api/client/reports/**", "/api/client/contracts/**");
    }

    @Override
    public void addCorsMappings(CorsRegistry registry) {
        registry.addMapping("/**")
                .allowedOriginPatterns("*")
                .allowedMethods("GET", "POST", "PUT", "DELETE", "OPTIONS")
                .allowedHeaders("*")
                .allowCredentials(true);
    }
}