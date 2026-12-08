package com.contractradar.dto;

import com.contractradar.entity.ContractTemplate;
import com.contractradar.entity.LawArticle;
import com.contractradar.entity.RiskRule;

import java.util.List;

/**
 * 客户端审查上下文：管理端启用的模板、风险规则和法条。
 * disabledRiskTypes 用于让客户端过滤管理端已整体停用的风险类别。
 */
public record AnalysisContextResponse(
        List<ContractTemplate> templates,
        List<RiskRule> riskRules,
        List<LawArticle> laws,
        List<String> disabledRiskTypes,
        List<RiskRule> disabledRules
) {
}
