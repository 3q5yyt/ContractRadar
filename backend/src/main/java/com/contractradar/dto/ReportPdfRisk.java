package com.contractradar.dto;

import java.util.List;

public record ReportPdfRisk(
        String level,
        String riskType,
        String title,
        String clauseTitle,
        String clauseText,
        String reason,
        String consequence,
        String suggestion,
        String revisedClause,
        boolean accepted,
        List<String> legalBases,
        List<ReportPdfNegotiation> negotiation
) {
}
