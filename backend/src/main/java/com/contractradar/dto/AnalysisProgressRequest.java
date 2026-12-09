package com.contractradar.dto;

/**
 * 用户接受/取消修改建议后的进度，用于历史记录恢复。
 */
public record AnalysisProgressRequest(
        String acceptedRiskIds,
        String revisedContractJson
) {
}
