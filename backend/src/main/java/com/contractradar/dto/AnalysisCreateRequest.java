package com.contractradar.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;

public record AnalysisCreateRequest(
        @NotBlank(message = "合同名称不能为空") String contractName,
        @NotNull(message = "风险分不能为空")
        @Min(value = 0, message = "风险分不能小于 0")
        @Max(value = 100, message = "风险分不能大于 100")
        Integer overallScore,
        @NotNull(message = "高风险数量不能为空") @Min(0) Integer highCount,
        @NotNull(message = "中风险数量不能为空") @Min(0) Integer mediumCount,
        @NotNull(message = "低风险数量不能为空") @Min(0) Integer lowCount,
        String summary,
        String source,
        @NotBlank(message = "分析结果不能为空") String resultJson,
        String contractJson,
        String revisedContractJson,
        String acceptedRiskIds
) {
}
