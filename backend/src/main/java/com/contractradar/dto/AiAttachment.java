package com.contractradar.dto;

public record AiAttachment(
        String base64,
        String name,
        String mime
) {
}