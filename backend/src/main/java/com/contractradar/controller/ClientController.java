package com.contractradar.controller;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.contractradar.common.ApiResponse;
import com.contractradar.common.BizException;
import com.contractradar.dto.AnalysisContextResponse;
import com.contractradar.dto.AnalysisCreateRequest;
import com.contractradar.dto.AnalysisPageResponse;
import com.contractradar.dto.AnalysisProgressRequest;
import com.contractradar.dto.FeedbackRequest;
import com.contractradar.entity.AnalysisRecord;
import com.contractradar.entity.AppUser;
import com.contractradar.entity.ContractTemplate;
import com.contractradar.entity.Feedback;
import com.contractradar.entity.LawArticle;
import com.contractradar.entity.RiskRule;
import com.contractradar.mapper.AnalysisRecordMapper;
import com.contractradar.mapper.ContractTemplateMapper;
import com.contractradar.mapper.FeedbackMapper;
import com.contractradar.mapper.LawArticleMapper;
import com.contractradar.mapper.RiskRuleMapper;
import jakarta.validation.Valid;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDateTime;
import java.util.List;

@RestController
@RequestMapping("/api/client")
public class ClientController {

    private final ContractTemplateMapper templateMapper;
    private final LawArticleMapper lawArticleMapper;
    private final RiskRuleMapper riskRuleMapper;
    private final AnalysisRecordMapper analysisRecordMapper;
    private final FeedbackMapper feedbackMapper;

    public ClientController(ContractTemplateMapper templateMapper,
                            LawArticleMapper lawArticleMapper,
                            RiskRuleMapper riskRuleMapper,
                            AnalysisRecordMapper analysisRecordMapper,
                            FeedbackMapper feedbackMapper) {
        this.templateMapper = templateMapper;
        this.lawArticleMapper = lawArticleMapper;
        this.riskRuleMapper = riskRuleMapper;
        this.analysisRecordMapper = analysisRecordMapper;
        this.feedbackMapper = feedbackMapper;
    }

    @GetMapping("/analysis-context")
    public ApiResponse<AnalysisContextResponse> analysisContext() {
        List<ContractTemplate> templates = templateMapper.selectList(
                Wrappers.<ContractTemplate>lambdaQuery()
                        .eq(ContractTemplate::getStatus, 1)
                        .orderByDesc(ContractTemplate::getUpdatedAt));
        List<RiskRule> allRules = riskRuleMapper.selectList(
                Wrappers.<RiskRule>lambdaQuery().orderByDesc(RiskRule::getUpdatedAt));
        List<RiskRule> enabledRules = allRules.stream()
                .filter(rule -> Integer.valueOf(1).equals(rule.getStatus()))
                .toList();
        List<RiskRule> disabledRules = allRules.stream()
                .filter(rule -> !Integer.valueOf(1).equals(rule.getStatus()))
                .toList();
        List<String> disabledRiskTypes = allRules.stream()
                .map(RiskRule::getRiskType)
                .filter(type -> type != null && !type.isBlank())
                .distinct()
                .filter(type -> enabledRules.stream()
                        .noneMatch(rule -> type.equals(rule.getRiskType())))
                .toList();
        List<LawArticle> laws = lawArticleMapper.selectList(
                Wrappers.<LawArticle>lambdaQuery()
                        .eq(LawArticle::getStatus, 1)
                        .orderByAsc(LawArticle::getLawName)
                        .orderByAsc(LawArticle::getArticleNo));
        return ApiResponse.ok(new AnalysisContextResponse(templates, enabledRules, laws,
                disabledRiskTypes, disabledRules));
    }

    @GetMapping("/templates")
    public ApiResponse<List<ContractTemplate>> templates() {
        return ApiResponse.ok(templateMapper.selectList(
                Wrappers.<ContractTemplate>lambdaQuery()
                        .eq(ContractTemplate::getStatus, 1)
                        .orderByDesc(ContractTemplate::getUpdatedAt)));
    }

    @GetMapping("/laws")
    public ApiResponse<List<LawArticle>> laws(@RequestParam(required = false) String keyword) {
        LambdaQueryWrapper<LawArticle> query = Wrappers.lambdaQuery();
        query.eq(LawArticle::getStatus, 1);
        if (StringUtils.hasText(keyword)) {
            query.and(w -> w.like(LawArticle::getLawName, keyword)
                    .or().like(LawArticle::getArticleNo, keyword)
                    .or().like(LawArticle::getKeywords, keyword)
                    .or().like(LawArticle::getContent, keyword));
        }
        query.orderByAsc(LawArticle::getLawName).orderByAsc(LawArticle::getArticleNo);
        return ApiResponse.ok(lawArticleMapper.selectList(query));
    }

    @GetMapping("/analyses")
    public ApiResponse<List<AnalysisRecord>> analyses(@RequestAttribute("appUser") AppUser user) {
        LambdaQueryWrapper<AnalysisRecord> query = Wrappers.lambdaQuery();
        query.eq(AnalysisRecord::getUserId, user.getId());
        query.orderByDesc(AnalysisRecord::getCreatedAt).last("LIMIT 50");
        return ApiResponse.ok(analysisRecordMapper.selectList(query));
    }

    @GetMapping("/analyses/page")
    public ApiResponse<AnalysisPageResponse> analysesPage(@RequestAttribute("appUser") AppUser user,
                                                           @RequestParam(defaultValue = "") String keyword,
                                                           @RequestParam(defaultValue = "0") int days,
                                                           @RequestParam(defaultValue = "0") int page,
                                                           @RequestParam(defaultValue = "10") int size) {
        int safeSize = Math.min(Math.max(size, 1), 30);
        int safePage = Math.max(page, 0);
        LambdaQueryWrapper<AnalysisRecord> query = Wrappers.lambdaQuery();
        query.eq(AnalysisRecord::getUserId, user.getId())
                .isNotNull(AnalysisRecord::getResultJson)
                .ne(AnalysisRecord::getResultJson, "")
                .ne(AnalysisRecord::getResultJson, "{}")
                .ne(AnalysisRecord::getSource, "mock");
        if (StringUtils.hasText(keyword)) {
            query.like(AnalysisRecord::getContractName, keyword.trim());
        }
        if (days > 0) {
            query.ge(AnalysisRecord::getCreatedAt, LocalDateTime.now().minusDays(days));
        }
        long total = analysisRecordMapper.selectCount(query);
        query.orderByDesc(AnalysisRecord::getCreatedAt)
                .last("LIMIT " + safeSize + " OFFSET " + (safePage * safeSize));
        List<AnalysisRecord> records = analysisRecordMapper.selectList(query);
        boolean hasMore = (long) (safePage + 1) * safeSize < total;
        return ApiResponse.ok(new AnalysisPageResponse(records, total, hasMore));
    }

    @DeleteMapping("/analyses/{id}")
    public ApiResponse<Void> deleteAnalysis(@PathVariable Long id,
                                             @RequestAttribute("appUser") AppUser user) {
        AnalysisRecord record = analysisRecordMapper.selectById(id);
        if (record == null || !user.getId().equals(record.getUserId())) {
            throw new BizException("分析记录不存在");
        }
        analysisRecordMapper.deleteById(id);
        return ApiResponse.ok(null);
    }

    @GetMapping("/analyses/{id}")
    public ApiResponse<AnalysisRecord> analysis(@PathVariable Long id,
                                                @RequestAttribute("appUser") AppUser user) {
        AnalysisRecord record = analysisRecordMapper.selectById(id);
        if (record == null || !user.getId().equals(record.getUserId())) {
            throw new BizException("分析记录不存在");
        }
        return ApiResponse.ok(record);
    }

    @PostMapping("/analyses")
    public ApiResponse<AnalysisRecord> saveAnalysis(@RequestAttribute("appUser") AppUser user,
                                                    @Valid @RequestBody AnalysisCreateRequest request) {
        AnalysisRecord record = new AnalysisRecord();
        record.setUserId(user.getId());
        record.setContractName(request.contractName().trim());
        record.setOverallScore(request.overallScore());
        record.setHighCount(request.highCount());
        record.setMediumCount(request.mediumCount());
        record.setLowCount(request.lowCount());
        record.setSummary(request.summary() == null ? "" : request.summary());
        record.setSource(StringUtils.hasText(request.source()) ? request.source() : "api");
        record.setResultJson(request.resultJson());
        record.setContractJson(request.contractJson());
        record.setRevisedContractJson(request.revisedContractJson());
        record.setAcceptedRiskIds(request.acceptedRiskIds());
        record.setCreatedAt(LocalDateTime.now());
        analysisRecordMapper.insert(record);
        return ApiResponse.ok(record);
    }

    @PutMapping("/analyses/{id}/progress")
    public ApiResponse<AnalysisRecord> updateProgress(@PathVariable Long id,
                                                      @RequestAttribute("appUser") AppUser user,
                                                      @RequestBody AnalysisProgressRequest request) {
        AnalysisRecord record = analysisRecordMapper.selectById(id);
        if (record == null || !user.getId().equals(record.getUserId())) {
            throw new BizException("分析记录不存在");
        }
        record.setAcceptedRiskIds(request.acceptedRiskIds());
        record.setRevisedContractJson(request.revisedContractJson());
        analysisRecordMapper.updateById(record);
        return ApiResponse.ok(record);
    }

    @DeleteMapping("/analyses")
    public ApiResponse<Void> clearAnalyses(@RequestAttribute("appUser") AppUser user) {
        analysisRecordMapper.delete(Wrappers.<AnalysisRecord>lambdaQuery()
                .eq(AnalysisRecord::getUserId, user.getId()));
        return ApiResponse.ok(null);
    }

    @PostMapping("/feedback")
    public ApiResponse<Feedback> feedback(@RequestAttribute("appUser") AppUser user,
                                          @Valid @RequestBody FeedbackRequest request) {
        if (request.analysisId() != null) {
            AnalysisRecord record = analysisRecordMapper.selectById(request.analysisId());
            if (record == null || !user.getId().equals(record.getUserId())) {
                throw new BizException("分析记录不存在");
            }
        }
        Feedback feedback = new Feedback();
        feedback.setAnalysisId(request.analysisId());
        feedback.setUserId(user.getId());
        feedback.setContent(request.content());
        feedback.setStatus(0);
        feedback.setCreatedAt(LocalDateTime.now());
        feedbackMapper.insert(feedback);
        return ApiResponse.ok(feedback);
    }
}