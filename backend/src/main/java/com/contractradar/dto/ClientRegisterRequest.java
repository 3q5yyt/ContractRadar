package com.contractradar.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record ClientRegisterRequest(
        @NotBlank(message = "用户名不能为空")
        @Size(min = 3, max = 32, message = "用户名长度为 3-32 个字符")
        String username,
        @NotBlank(message = "密码不能为空")
        @Size(min = 6, max = 64, message = "密码至少 6 个字符")
        String password,
        @Size(max = 32, message = "昵称不能超过 32 个字符")
        String nickname,
        @Size(max = 32, message = "手机号不能超过 32 个字符")
        String phone
) {
}
