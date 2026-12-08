package com.contractradar.dto;

import java.util.List;

public record ReportPdfRequest(
        String contractName,
        String analyzedAt,
        int originalScore,
        int currentScore,
        int highCount,
        int mediumCount,
        int lowCount,
        String summary,
        int acceptedCount,
        List<ReportPdfRisk> risks
) {
}
