package com.contractradar.controller;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.contractradar.auth.JwtService;
import com.contractradar.common.ApiResponse;
import com.contractradar.common.BizException;
import com.contractradar.dto.ClientLoginResponse;
import com.contractradar.dto.ClientRegisterRequest;
import com.contractradar.dto.DeleteAccountRequest;
import com.contractradar.dto.LoginRequest;
import com.contractradar.dto.PasswordChangeRequest;
import com.contractradar.dto.ProfileUpdateRequest;
import com.contractradar.entity.AnalysisRecord;
import com.contractradar.entity.AppUser;
import com.contractradar.entity.Feedback;
import com.contractradar.mapper.AnalysisRecordMapper;
import com.contractradar.mapper.AppUserMapper;
import com.contractradar.mapper.FeedbackMapper;
import jakarta.validation.Valid;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDateTime;

@RestController
@RequestMapping("/api/client")
public class ClientAuthController {

    private final AppUserMapper appUserMapper;
    private final AnalysisRecordMapper analysisRecordMapper;
    private final FeedbackMapper feedbackMapper;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;

    public ClientAuthController(AppUserMapper appUserMapper,
                                AnalysisRecordMapper analysisRecordMapper,
                                FeedbackMapper feedbackMapper,
                                PasswordEncoder passwordEncoder,
                                JwtService jwtService) {
        this.appUserMapper = appUserMapper;
        this.analysisRecordMapper = analysisRecordMapper;
        this.feedbackMapper = feedbackMapper;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
    }

    @PostMapping("/auth/register")
    public ApiResponse<ClientLoginResponse> register(@Valid @RequestBody ClientRegisterRequest request) {
        String username = request.username().trim();
        if (username.length() < 3) {
            throw new BizException("用户名至少 3 个字符");
        }
        Long count = appUserMapper.selectCount(
                Wrappers.<AppUser>lambdaQuery().eq(AppUser::getUsername, username));
        if (count != null && count > 0) {
            throw new BizException("用户名已存在");
        }

        AppUser user = new AppUser();
        user.setUsername(username);
        user.setPassword(passwordEncoder.encode(request.password()));
        user.setNickname(StringUtils.hasText(request.nickname()) ? request.nickname().trim() : username);
        user.setPhone(StringUtils.hasText(request.phone()) ? request.phone().trim() : "");
        user.setAvatar("emerald");
        user.setStatus(1);
        user.setCreatedAt(LocalDateTime.now());
        appUserMapper.insert(user);

        String token = jwtService.createToken(user.getUsername(), "USER");
        return ApiResponse.ok(new ClientLoginResponse(token, user));
    }

    @PostMapping("/auth/login")
    public ApiResponse<ClientLoginResponse> login(@Valid @RequestBody LoginRequest request) {
        AppUser user = appUserMapper.selectOne(
                Wrappers.<AppUser>lambdaQuery().eq(AppUser::getUsername, request.username().trim()));
        if (user == null || !passwordEncoder.matches(request.password(), user.getPassword())) {
            throw new BizException("用户名或密码错误");
        }
        if (user.getStatus() != null && user.getStatus() == 0) {
            throw new BizException("账号已停用");
        }
        String token = jwtService.createToken(user.getUsername(), "USER");
        return ApiResponse.ok(new ClientLoginResponse(token, user));
    }

    @GetMapping("/auth/me")
    public ApiResponse<AppUser> me(@RequestAttribute("appUser") AppUser user) {
        return ApiResponse.ok(user);
    }

    @PutMapping("/profile")
    public ApiResponse<AppUser> updateProfile(@RequestAttribute("appUser") AppUser user,
                                              @Valid @RequestBody ProfileUpdateRequest request) {
        user.setNickname(request.nickname().trim());
        user.setPhone(StringUtils.hasText(request.phone()) ? request.phone().trim() : "");
        if (StringUtils.hasText(request.avatar())) {
            user.setAvatar(request.avatar().trim());
        }
        appUserMapper.updateById(user);
        return ApiResponse.ok(user);
    }

    @PutMapping("/password")
    public ApiResponse<Void> changePassword(@RequestAttribute("appUser") AppUser user,
                                            @Valid @RequestBody PasswordChangeRequest request) {
        if (!passwordEncoder.matches(request.oldPassword(), user.getPassword())) {
            throw new BizException("当前密码错误");
        }
        if (request.oldPassword().equals(request.newPassword())) {
            throw new BizException("新密码不能与当前密码相同");
        }
        user.setPassword(passwordEncoder.encode(request.newPassword()));
        appUserMapper.updateById(user);
        return ApiResponse.ok(null);
    }

    @PostMapping("/account/delete")
    public ApiResponse<Void> deleteAccount(@RequestAttribute("appUser") AppUser user,
                                           @Valid @RequestBody DeleteAccountRequest request) {
        if (!passwordEncoder.matches(request.password(), user.getPassword())) {
            throw new BizException("密码错误，无法注销账号");
        }
        analysisRecordMapper.delete(Wrappers.<AnalysisRecord>lambdaQuery()
                .eq(AnalysisRecord::getUserId, user.getId()));
        feedbackMapper.delete(Wrappers.<Feedback>lambdaQuery()
                .eq(Feedback::getUserId, user.getId()));
        appUserMapper.deleteById(user.getId());
        return ApiResponse.ok(null);
    }
}
