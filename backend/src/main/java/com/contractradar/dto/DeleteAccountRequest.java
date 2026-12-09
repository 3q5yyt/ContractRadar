package com.contractradar.dto;

import jakarta.validation.constraints.NotBlank;

public record DeleteAccountRequest(
        @NotBlank(message = "请输入密码确认注销") String password
) {
}
