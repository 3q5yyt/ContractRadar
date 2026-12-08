package com.contractradar.dto;

import jakarta.validation.constraints.NotBlank;

public record AiConfigRequest(
        @NotBlank(message = "API 地址不能为空") String baseUrl,
        @NotBlank(message = "文件解析地址不能为空") String filesUrl,
        @NotBlank(message = "文本模型不能为空") String model,
        @NotBlank(message = "视觉模型不能为空") String visionModel,
        String apiKey
) {
}
