package com.contractradar.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public record ClientRegisterRequest(
        @NotBlank(message = "用户名不能为空")
        @Pattern(regexp = "^[A-Za-z0-9_]{3,20}$", message = "用户名需为 3-20 位字母、数字或下划线")
        String username,
        @NotBlank(message = "密码不能为空")
        @Size(min = 6, max = 32, message = "密码长度为 6-32 个字符")
        String password,
        @Size(max = 20, message = "昵称不能超过 20 个字符")
        String nickname,
        @Pattern(regexp = "^$|^1[3-9]\\d{9}$", message = "请输入 11 位手机号")
        String phone
) {
}
