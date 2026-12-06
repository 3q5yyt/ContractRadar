package com.contractradar.auth;

import com.auth0.jwt.interfaces.DecodedJWT;
import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.contractradar.entity.AppUser;
import com.contractradar.mapper.AppUserMapper;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;

import java.io.IOException;

@Component
public class ClientJwtInterceptor implements HandlerInterceptor {

    private final JwtService jwtService;
    private final AppUserMapper appUserMapper;

    public ClientJwtInterceptor(JwtService jwtService, AppUserMapper appUserMapper) {
        this.jwtService = jwtService;
        this.appUserMapper = appUserMapper;
    }

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) throws Exception {
        if ("OPTIONS".equalsIgnoreCase(request.getMethod())) {
            return true;
        }
        String header = request.getHeader("Authorization");
        if (header == null || !header.startsWith("Bearer ")) {
            writeUnauthorized(response, "请先登录");
            return false;
        }
        try {
            DecodedJWT jwt = jwtService.verify(header.substring(7));
            if (!"USER".equals(jwt.getClaim("role").asString())) {
                writeUnauthorized(response, "请使用客户端账号登录");
                return false;
            }
            AppUser user = appUserMapper.selectOne(
                    Wrappers.<AppUser>lambdaQuery().eq(AppUser::getUsername, jwt.getSubject()));
            if (user == null) {
                writeUnauthorized(response, "用户不存在");
                return false;
            }
            if (user.getStatus() != null && user.getStatus() == 0) {
                writeUnauthorized(response, "账号已停用");
                return false;
            }
            request.setAttribute("appUser", user);
            return true;
        } catch (Exception e) {
            writeUnauthorized(response, "登录已过期，请重新登录");
            return false;
        }
    }

    private void writeUnauthorized(HttpServletResponse response, String message) throws IOException {
        response.setStatus(HttpServletResponse.SC_UNAUTHORIZED);
        response.setContentType("application/json;charset=UTF-8");
        response.getWriter().write("{\"code\":401,\"message\":\"" + message + "\",\"data\":null}");
    }
}
