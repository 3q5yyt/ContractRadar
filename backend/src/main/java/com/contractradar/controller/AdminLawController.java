package com.contractradar.controller;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.contractradar.common.ApiResponse;
import com.contractradar.common.BizException;
import com.contractradar.dto.LawAiSearchRequest;
import com.contractradar.dto.LawAiSearchResponse;
import com.contractradar.entity.LawArticle;
import com.contractradar.mapper.LawArticleMapper;
import com.contractradar.service.LawAiSearchService;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDateTime;
import java.util.List;

@RestController
@RequestMapping("/api/admin/laws")
public class AdminLawController {

    private final LawArticleMapper lawArticleMapper;
    private final LawAiSearchService lawAiSearchService;

    public AdminLawController(LawArticleMapper lawArticleMapper,
                              LawAiSearchService lawAiSearchService) {
        this.lawArticleMapper = lawArticleMapper;
        this.lawAiSearchService = lawAiSearchService;
    }

    @GetMapping
    public ApiResponse<List<LawArticle>> list(@RequestParam(required = false) String keyword) {
        LambdaQueryWrapper<LawArticle> query = Wrappers.lambdaQuery();
        if (StringUtils.hasText(keyword)) {
            query.and(w -> w.like(LawArticle::getLawName, keyword)
                    .or().like(LawArticle::getArticleNo, keyword)
                    .or().like(LawArticle::getKeywords, keyword)
                    .or().like(LawArticle::getContent, keyword));
        }
        query.orderByAsc(LawArticle::getLawName).orderByAsc(LawArticle::getArticleNo);
        return ApiResponse.ok(lawArticleMapper.selectList(query));
    }

    @PostMapping("/ai-search")
    public ApiResponse<LawAiSearchResponse> aiSearch(@RequestBody LawAiSearchRequest request) {
        if (request == null || !StringUtils.hasText(request.keywords())) {
            throw new BizException("请先选择或输入关键词");
        }
        String keywords = request.keywords().trim();
        if (keywords.length() > 200) {
            throw new BizException("关键词不能超过 200 个字符");
        }
        int limit = request.limit() == null ? 8 : request.limit();
        return ApiResponse.ok(new LawAiSearchResponse(keywords, lawAiSearchService.search(keywords, limit)));
    }

    @PostMapping
    public ApiResponse<LawArticle> create(@RequestBody LawArticle body) {
        body.setId(null);
        if (body.getStatus() == null) {
            body.setStatus(1);
        }
        if (body.getVerified() == null) {
            body.setVerified(0);
        }
        validateSource(body);
        body.setUpdatedAt(LocalDateTime.now());
        lawArticleMapper.insert(body);
        return ApiResponse.ok(body);
    }

    @PutMapping("/{id}")
    public ApiResponse<LawArticle> update(@PathVariable Long id, @RequestBody LawArticle body) {
        LawArticle existing = lawArticleMapper.selectById(id);
        if (existing == null) {
            throw new BizException("法条不存在");
        }
        body.setId(id);
        if (body.getStatus() == null) {
            body.setStatus(existing.getStatus());
        }
        if (body.getSourceUrl() == null) {
            body.setSourceUrl(existing.getSourceUrl());
        }
        if (body.getVerified() == null) {
            body.setVerified(existing.getVerified());
        }
        validateSource(body);
        body.setUpdatedAt(LocalDateTime.now());
        lawArticleMapper.updateById(body);
        return ApiResponse.ok(lawArticleMapper.selectById(id));
    }

    private void validateSource(LawArticle body) {
        if (Integer.valueOf(1).equals(body.getVerified()) && !StringUtils.hasText(body.getSourceUrl())) {
            throw new BizException("标记为已核对的法条必须填写官方来源链接");
        }
        if (StringUtils.hasText(body.getSourceUrl())) {
            String url = body.getSourceUrl().toLowerCase();
            if (!(url.startsWith("http") && (url.contains(".gov.cn") || url.contains("court.gov.cn")))) {
                throw new BizException("官方来源必须使用政府或法院官方网站链接");
            }
        }
    }

    @DeleteMapping("/{id}")
    public ApiResponse<Void> delete(@PathVariable Long id) {
        lawArticleMapper.deleteById(id);
        return ApiResponse.ok(null);
    }
}