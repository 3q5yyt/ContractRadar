package com.contractradar.controller;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.contractradar.common.ApiResponse;
import com.contractradar.common.BizException;
import com.contractradar.entity.ContractTemplate;
import com.contractradar.mapper.ContractTemplateMapper;
import com.contractradar.service.ExportTemplateService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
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
@RequestMapping("/api/admin/templates")
public class AdminTemplateController {

    private final ContractTemplateMapper templateMapper;
    private final ExportTemplateService exportTemplates;
    private final ObjectMapper objectMapper;

    public AdminTemplateController(ContractTemplateMapper templateMapper,
                                   ExportTemplateService exportTemplates,
                                   ObjectMapper objectMapper) {
        this.templateMapper = templateMapper;
        this.exportTemplates = exportTemplates;
        this.objectMapper = objectMapper;
    }

    @GetMapping
    public ApiResponse<List<ContractTemplate>> list(@RequestParam(required = false) String keyword) {
        LambdaQueryWrapper<ContractTemplate> query = Wrappers.lambdaQuery();
        if (StringUtils.hasText(keyword)) {
            query.and(w -> w.like(ContractTemplate::getName, keyword)
                    .or().like(ContractTemplate::getCategory, keyword));
        }
        query.orderByDesc(ContractTemplate::getUpdatedAt);
        return ApiResponse.ok(templateMapper.selectList(query));
    }

    @PostMapping
    public ApiResponse<ContractTemplate> create(@RequestBody ContractTemplate body) {
        body.setId(null);
        if (body.getStatus() == null) {
            body.setStatus(1);
        }
        validateStructure(body);
        body.setUpdatedAt(LocalDateTime.now());
        templateMapper.insert(body);
        return ApiResponse.ok(body);
    }

    @PutMapping("/{id}")
    public ApiResponse<ContractTemplate> update(@PathVariable Long id,
                                                 @RequestBody JsonNode bodyNode) {
        ContractTemplate existing = templateMapper.selectById(id);
        if (existing == null) {
            throw new BizException("合同模板不存在");
        }
        ContractTemplate body;
        try {
            body = objectMapper.treeToValue(bodyNode, ContractTemplate.class);
        } catch (Exception e) {
            throw new BizException("合同模板请求格式无效");
        }
        body.setId(id);
        if (!bodyNode.has("name")) {
            body.setName(existing.getName());
        }
        if (!bodyNode.has("category")) {
            body.setCategory(existing.getCategory());
        }
        if (!bodyNode.has("content")) {
            body.setContent(existing.getContent());
        }
        if (!bodyNode.has("status") || body.getStatus() == null) {
            body.setStatus(existing.getStatus());
        }
        if (!bodyNode.has("templateJson")) {
            body.setTemplateJson(existing.getTemplateJson());
        }
        validateStructure(body);
        body.setUpdatedAt(LocalDateTime.now());
        if (bodyNode.has("templateJson") && bodyNode.get("templateJson").isNull()) {
            templateMapper.update(null, Wrappers.<ContractTemplate>lambdaUpdate()
                    .eq(ContractTemplate::getId, id)
                    .set(ContractTemplate::getTemplateJson, null)
                    .set(ContractTemplate::getName, body.getName())
                    .set(ContractTemplate::getCategory, body.getCategory())
                    .set(ContractTemplate::getContent, body.getContent())
                    .set(ContractTemplate::getStatus, body.getStatus())
                    .set(ContractTemplate::getUpdatedAt, body.getUpdatedAt()));
        } else {
            templateMapper.updateById(body);
        }
        return ApiResponse.ok(templateMapper.selectById(id));
    }

    private void validateStructure(ContractTemplate body) {
        if (!StringUtils.hasText(body.getName()) || body.getName().length() > 128) {
            throw new BizException("模板名称不能为空且不能超过 128 个字符");
        }
        if (body.getCategory() != null && body.getCategory().length() > 64) {
            throw new BizException("模板分类不能超过 64 个字符");
        }
        if (body.getTemplateJson() != null) {
            exportTemplates.parse(body.getTemplateJson());
        }
    }

    @DeleteMapping("/{id}")
    public ApiResponse<Void> delete(@PathVariable Long id) {
        templateMapper.deleteById(id);
        return ApiResponse.ok(null);
    }
}