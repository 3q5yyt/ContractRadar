package com.contractradar.dto;

public record LawAiCandidate(
        String lawName,
        String articleNo,
        String content,
        String keywords,
        String effectiveDate,
        String sourceUrl,
        String confidence,
        String reason,
        boolean duplicate,
        Long existingId,
        String existingContent
) {
}
