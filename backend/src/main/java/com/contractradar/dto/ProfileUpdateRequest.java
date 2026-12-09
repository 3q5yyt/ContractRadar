package com.contractradar.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public record ProfileUpdateRequest(
        @NotBlank(message = "昵称不能为空")
        @Size(max = 20, message = "昵称不能超过 20 个字符")
        String nickname,
        @Pattern(regexp = "^$|^1[3-9]\\d{9}$", message = "请输入 11 位手机号")
        String phone,
        @Pattern(regexp = "^(emerald|gold|blue|rose)?$", message = "头像样式不合法")
        String avatar
) {
}
