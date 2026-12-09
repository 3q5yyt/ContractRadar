package com.contractradar.dto;

import com.contractradar.entity.AnalysisRecord;

import java.util.List;

/**
 * 历史记录分页结果。
 */
public record AnalysisPageResponse(
        List<AnalysisRecord> records,
        long total,
        boolean hasMore
) {
}
