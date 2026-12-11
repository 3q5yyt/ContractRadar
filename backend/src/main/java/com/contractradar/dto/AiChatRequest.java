package com.contractradar.dto;

import java.util.List;

public record AiChatRequest(
        List<AiChatMessage> messages,
        Double temperature,
        Integer maxTokens,
        String attachmentBase64,
        String attachmentName,
        String attachmentMime,
        List<AiAttachment> attachments
) {
}
