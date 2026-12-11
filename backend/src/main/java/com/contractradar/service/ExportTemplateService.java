package com.contractradar.service;

import com.contractradar.common.BizException;
import com.contractradar.dto.ContractPdfRequest;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Explicit, deterministic export structure. It never edits supplied clause text. */
@Service
public class ExportTemplateService {
    private static final int MAX_SECTIONS = 30;
    private static final int MAX_TITLE = 120;
    private static final int MAX_KEYWORDS = 500;
    private static final int MAX_CONTENT = 5000;
    private static final int MAX_JSON = 100000;
    private static final Set<String> VARIABLES = Set.of("contractName", "parties", "address", "signedDate");
    private static final Pattern PLACEHOLDER = Pattern.compile("\\{\\{([^{}]*)}}");
    private final ObjectMapper objectMapper;

    public ExportTemplateService(ObjectMapper objectMapper) {
        this.objectMapper = objectMapper;
    }

    public record Section(String title, List<String> keywords, String content) { }

    public List<Section> parse(String json) {
        try {
            if (!StringUtils.hasText(json)) {
                throw new IllegalArgumentException("必须提供结构化 templateJson");
            }
            JsonNode root = objectMapper.readTree(json);
            requireFields(root, Set.of("sections"));
            JsonNode sections = root.get("sections");
            if (sections == null || !sections.isArray() || sections.isEmpty() || sections.size() > MAX_SECTIONS) {
                throw new IllegalArgumentException("sections 必须为包含 1 至 " + MAX_SECTIONS + " 项的数组");
            }
            if (json.length() > MAX_JSON) {
                throw new IllegalArgumentException("templateJson 不能超过 " + MAX_JSON + " 个字符");
            }
            List<Section> result = new ArrayList<>();
            for (JsonNode section : sections) {
                requireFields(section, Set.of("title", "keywords", "content"));
                String title = requiredText(section.get("title"), "title");
                String keywords = requiredText(section.get("keywords"), "keywords");
                if (title.length() > MAX_TITLE || keywords.length() > MAX_KEYWORDS) {
                    throw new IllegalArgumentException("章节标题或关键词超出长度限制");
                }
                List<String> terms = new ArrayList<>();
                for (String keyword : keywords.split(",", -1)) {
                    if (keyword.isBlank() || keyword.contains("{{") || keyword.contains("}}")) {
                        throw new IllegalArgumentException("keywords 必须为英文逗号分隔的非空字面关键词");
                    }
                    terms.add(keyword.trim());
                }
                JsonNode contentNode = section.get("content");
                if (contentNode != null && !contentNode.isNull() && !contentNode.isTextual()) {
                    throw new IllegalArgumentException("content 必须是字符串");
                }
                String content = contentNode == null || contentNode.isNull() ? "" : contentNode.asText();
                if (content.length() > MAX_CONTENT) {
                    throw new IllegalArgumentException("章节草稿内容超出长度限制");
                }
                validatePlaceholders(title);
                validatePlaceholders(content);
                result.add(new Section(title, List.copyOf(terms), content));
            }
            return List.copyOf(result);
        } catch (Exception e) {
            throw new BizException("导出模板结构无效：" + e.getMessage());
        }
    }

    private void requireFields(JsonNode node, Set<String> allowed) {
        if (node == null || !node.isObject()) {
            throw new IllegalArgumentException("模板及章节必须为对象");
        }
        node.fieldNames().forEachRemaining(field -> {
            if (!allowed.contains(field)) {
                throw new IllegalArgumentException("未知字段：" + field);
            }
        });
    }

    private String requiredText(JsonNode node, String name) {
        if (node == null || !node.isTextual() || node.asText().isBlank()) {
            throw new IllegalArgumentException(name + " 必须是非空字符串");
        }
        return node.asText();
    }

    private void validatePlaceholders(String value) {
        Matcher matcher = PLACEHOLDER.matcher(value);
        while (matcher.find()) {
            if (!VARIABLES.contains(matcher.group(1))) {
                throw new IllegalArgumentException("未知占位符：" + matcher.group());
            }
        }
        String remainder = matcher.reset().replaceAll("");
        if (remainder.contains("{{") || remainder.contains("}}")) {
            throw new IllegalArgumentException("占位符格式应为 {{contractName}}、{{parties}}、{{address}} 或 {{signedDate}}");
        }
    }

    public String render(String value, ContractPdfRequest request) {
        Map<String, String> values = Map.of(
                "contractName", filled(request.contractName()), "parties", filled(request.parties()),
                "address", filled(request.address()), "signedDate", filled(request.signedDate()));
        Matcher matcher = PLACEHOLDER.matcher(value);
        StringBuilder result = new StringBuilder();
        while (matcher.find()) {
            matcher.appendReplacement(result, Matcher.quoteReplacement(values.get(matcher.group(1))));
        }
        matcher.appendTail(result);
        return result.toString();
    }

    private String filled(String value) {
        return StringUtils.hasText(value) ? value : "待填写";
    }
}
