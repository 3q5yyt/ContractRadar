package com.contractradar.dto;

import java.time.LocalDateTime;

public record AiConfigView(
        String baseUrl,
        String filesUrl,
        String model,
        String visionModel,
        String apiKeyMasked,
        boolean hasApiKey,
        String keySource,
        LocalDateTime updatedAt
) {
}
