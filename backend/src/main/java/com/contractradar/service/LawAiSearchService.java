package com.contractradar.service;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.contractradar.common.BizException;
import com.contractradar.dto.AiChatMessage;
import com.contractradar.dto.AiChatRequest;
import com.contractradar.dto.LawAiCandidate;
import com.contractradar.entity.LawArticle;
import com.contractradar.mapper.LawArticleMapper;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/**
 * AI 只负责给出候选条文，最终必须由管理员到官方数据库核对后再入库。
 * 这里做白名单、格式、长度和重复校验，尽量降低模型编造条文的概率。
 */
@Service
public class LawAiSearchService {

    private static final int MAX_CANDIDATES = 8;

    private static final String SYSTEM_PROMPT = """
            你是中国法律法规检索助手，只处理房屋租赁合同相关法律依据。请根据用户给出的关键词，列出真实存在、现行有效的法律条文候选。

            必须遵守以下规则：
            1. 只能引用以下法律文件，名称必须完全一致：
            《中华人民共和国民法典》
            《中华人民共和国城市房地产管理法》
            《中华人民共和国民事诉讼法》
            《住房租赁条例》
            《最高人民法院关于审理城镇房屋租赁合同纠纷案件具体应用法律若干问题的解释》
            《中华人民共和国治安管理处罚法》
            《中华人民共和国消防法》
            2. 必须给出准确的法律名称、条号和条文原文；不确定的条文不要输出。
            3. 严禁编造、改写条号或原文；严禁引用已废止的《中华人民共和国合同法》。
            4. 只输出 JSON，不要输出 Markdown、解释或多余文字。格式：
            {"articles":[{"lawName":"《中华人民共和国民法典》","articleNo":"第七百一十二条","content":"……","effectiveDate":"2021-01-01","keywords":"维修,出租人","confidence":"high","reason":"……"}]}
            5. 最多返回 8 条，按与关键词的相关度从高到低排序。confidence 只能是 high、medium、low。
            """;

    private final AiProxyService aiProxyService;
    private final LawArticleMapper lawArticleMapper;
    private final ObjectMapper objectMapper;
    private final LawSourceService lawSourceService;

    public LawAiSearchService(AiProxyService aiProxyService,
                              LawArticleMapper lawArticleMapper,
                              ObjectMapper objectMapper,
                              LawSourceService lawSourceService) {
        this.aiProxyService = aiProxyService;
        this.lawArticleMapper = lawArticleMapper;
        this.objectMapper = objectMapper;
        this.lawSourceService = lawSourceService;
    }

    public List<LawAiCandidate> search(String keywords, int limit) {
        String userPrompt = "关键词：" + keywords + "\n请严格按 JSON 输出。";
        AiChatRequest request = new AiChatRequest(
                List.of(new AiChatMessage("system", SYSTEM_PROMPT),
                        new AiChatMessage("user", userPrompt)),
                0.1, 3000, null, null, null, null);
        String raw = aiProxyService.chat(request);
        JsonNode root = parseJson(raw);
        JsonNode articles = root.isArray() ? root : root.path("articles");
        if (!articles.isArray()) {
            throw new BizException("AI 未返回法条列表，请换关键词重试");
        }

        int max = Math.min(Math.max(limit, 1), MAX_CANDIDATES);
        List<LawAiCandidate> candidates = new ArrayList<>();
        Set<String> seen = new HashSet<>();
        for (JsonNode node : articles) {
            if (candidates.size() >= max) {
                break;
            }
            LawAiCandidate candidate = toCandidate(node, keywords);
            if (candidate == null) {
                continue;
            }
            String key = candidate.lawName() + "|" + candidate.articleNo();
            if (seen.add(key)) {
                candidates.add(candidate);
            }
        }
        if (candidates.isEmpty()) {
            throw new BizException("AI 未返回可用的法条候选，请换关键词重试");
        }
        return candidates;
    }

    private LawAiCandidate toCandidate(JsonNode node, String fallbackKeywords) {
        String lawName = canonicalLawName(text(node, "lawName"));
        if (lawName == null) {
            return null;
        }
        String articleNo = normalizeArticleNo(text(node, "articleNo"));
        if (articleNo == null) {
            return null;
        }
        String content = normalizeContent(text(node, "content"));
        if (content == null) {
            return null;
        }
        String keywords = normalizeKeywords(text(node, "keywords"), fallbackKeywords);
        String effectiveDate = text(node, "effectiveDate").trim();
        if (!effectiveDate.matches("\\d{4}-\\d{2}-\\d{2}")) {
            effectiveDate = "";
        }
        String confidence = text(node, "confidence").trim().toLowerCase(Locale.ROOT);
        if (!Set.of("high", "medium", "low").contains(confidence)) {
            confidence = "medium";
        }
        String reason = truncate(text(node, "reason").trim(), 500);
        String sourceUrl = lawSourceService.detailUrl(lawName);
        LawArticle existing = findExisting(lawName, articleNo);
        return new LawAiCandidate(
                lawName,
                articleNo,
                content,
                keywords,
                effectiveDate,
                sourceUrl,
                confidence,
                reason,
                existing != null,
                existing == null ? null : existing.getId(),
                existing == null ? null : existing.getContent()
        );
    }

    private String canonicalLawName(String raw) {
        String name = raw.replace("《", "").replace("》", "").replace(" ", "").trim();
        if (!StringUtils.hasText(name)) {
            return null;
        }
        if (name.contains("民法典")) {
            return "《中华人民共和国民法典》";
        }
        if (name.contains("城市房地产管理法")) {
            return "《中华人民共和国城市房地产管理法》";
        }
        if (name.contains("民事诉讼法")) {
            return "《中华人民共和国民事诉讼法》";
        }
        if (name.contains("住房租赁条例")) {
            return "《住房租赁条例》";
        }
        if (name.contains("城镇房屋租赁合同纠纷") || name.contains("房屋租赁合同纠纷案件")) {
            return "《最高人民法院关于审理城镇房屋租赁合同纠纷案件具体应用法律若干问题的解释》";
        }
        if (name.contains("治安管理处罚法")) {
            return "《中华人民共和国治安管理处罚法》";
        }
        if (name.contains("消防法")) {
            return "《中华人民共和国消防法》";
        }
        return null;
    }

    private String normalizeArticleNo(String raw) {
        String value = raw.replace(" ", "").replace("\u00a0", "").trim();
        if (value.matches("^第[0-9０-９一二三四五六七八九十百千零〇两]+条(之[一二三四五六七八九十]+)?$")) {
            return value;
        }
        if (value.matches("^[0-9０-９]+条$")) {
            return "第" + value;
        }
        return null;
    }

    private String normalizeContent(String raw) {
        String value = raw.trim();
        if ((value.startsWith("\"") && value.endsWith("\"")) || (value.startsWith("“") && value.endsWith("”"))) {
            value = value.substring(1, value.length() - 1).trim();
        }
        value = value.replace("\r\n", "\n").replace("\r", "\n");
        if (value.length() < 10) {
            return null;
        }
        return truncate(value, 3000);
    }

    private String normalizeKeywords(String raw, String fallback) {
        String value = StringUtils.hasText(raw) ? raw : fallback;
        List<String> items = new ArrayList<>();
        for (String item : value.replace("，", ",").split(",")) {
            String keyword = item.trim();
            if (StringUtils.hasText(keyword) && !items.contains(keyword)) {
                items.add(keyword);
            }
        }
        String joined = String.join(",", items);
        return truncate(joined, 255);
    }

    private LawArticle findExisting(String lawName, String articleNo) {
        List<LawArticle> rows = lawArticleMapper.selectList(
                Wrappers.<LawArticle>lambdaQuery()
                        .eq(LawArticle::getLawName, lawName)
                        .eq(LawArticle::getArticleNo, articleNo)
                        .last("LIMIT 1"));
        return rows.isEmpty() ? null : rows.get(0);
    }

    private JsonNode parseJson(String raw) {
        if (!StringUtils.hasText(raw)) {
            throw new BizException("AI 返回内容为空，请重试");
        }
        String text = raw.trim();
        if (text.startsWith("```")) {
            int firstNewline = text.indexOf('\n');
            if (firstNewline > 0) {
                text = text.substring(firstNewline + 1);
            }
            if (text.endsWith("```")) {
                text = text.substring(0, text.length() - 3);
            }
        }
        int start = text.indexOf('{');
        int end = text.lastIndexOf('}');
        if (start < 0 || end <= start) {
            throw new BizException("AI 返回格式无法解析，请重试");
        }
        try {
            return objectMapper.readTree(text.substring(start, end + 1));
        } catch (Exception e) {
            throw new BizException("AI 返回格式无法解析，请重试");
        }
    }

    private String text(JsonNode node, String field) {
        JsonNode value = node == null ? null : node.get(field);
        if (value == null || value.isNull()) {
            return "";
        }
        return value.asText("");
    }

    private String truncate(String value, int max) {
        if (value == null) {
            return "";
        }
        return value.length() > max ? value.substring(0, max) : value;
    }
}
