package com.contractradar.controller;

import com.contractradar.common.ApiResponse;
import com.contractradar.dto.AiConfigRequest;
import com.contractradar.dto.AiConfigView;
import com.contractradar.service.AiConfigService;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/admin/ai-config")
public class AdminAiConfigController {

    private final AiConfigService aiConfigService;

    public AdminAiConfigController(AiConfigService aiConfigService) {
        this.aiConfigService = aiConfigService;
    }

    @GetMapping
    public ApiResponse<AiConfigView> get() {
        return ApiResponse.ok(aiConfigService.view());
    }

    @PutMapping
    public ApiResponse<AiConfigView> update(@Valid @RequestBody AiConfigRequest request) {
        return ApiResponse.ok(aiConfigService.update(request));
    }
}
