package com.contractradar.dto;

public record ContractPdfClause(
        String title,
        String text,
        boolean changed,
        String originalText
) {
}
