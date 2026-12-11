package com.contractradar.service;

import com.contractradar.common.BizException;
import com.contractradar.dto.ContractPdfClause;
import com.contractradar.dto.ContractPdfRequest;
import com.contractradar.entity.ContractTemplate;
import com.contractradar.mapper.ContractTemplateMapper;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class ExportTemplateTest {
    private final ExportTemplateService templates = new ExportTemplateService(new ObjectMapper());
    private final ContractTemplateMapper mapper = mock(ContractTemplateMapper.class);
    private final ContractPdfService pdf = new ContractPdfService(mapper, templates);
    private final String schema = """
            {"sections":[
              {"title":"费用","keywords":"租金,押金","content":"不应替换用户正文"},
              {"title":"信息 {{contractName}}","keywords":"基本信息","content":"{{parties}} / {{address}} / {{signedDate}}"}
            ]}
            """;

    private ContractPdfRequest request(Long id, String source) {
        return new ContractPdfRequest("<合同>", "", null, " ", source, List.of(
                new ContractPdfClause("其他约定", "自定义<&>\n 原样保留  ", true, "旧条款"),
                new ContractPdfClause("押金退还", "押金修订原文 {{notATemplate}}", true, "押金不退"),
                new ContractPdfClause("租金支付", "租金修订原文", true, "旧租金")
        ), id);
    }

    private ContractTemplate template(String json, int status) {
        ContractTemplate template = new ContractTemplate();
        template.setTemplateJson(json);
        template.setStatus(status);
        when(mapper.selectById(1L)).thenReturn(template);
        return template;
    }

    @Test
    void preservesEveryClauseAndOnlyUsesFallbackForMissingSections() {
        template(schema, 1);
        String html = pdf.buildHtml(request(1L, "full"));
        assertTrue(html.contains("押金修订原文 {{notATemplate}}"));
        assertTrue(html.contains("租金修订原文"));
        assertTrue(html.contains("自定义&lt;&amp;&gt;<br/> 原样保留  "));
        assertFalse(html.contains("不应替换用户正文"));
        assertFalse(html.contains("押金不退"));
        assertTrue(html.indexOf("押金退还") < html.indexOf("租金支付"));
        assertTrue(html.indexOf("剩余条款") < html.indexOf("其他约定"));
        assertTrue(html.contains("模板草稿（待确认）"));
        assertTrue(html.contains("待填写 / 待填写 / 待填写"));
        assertTrue(html.contains("信息 &lt;合同&gt;"));
        for (var clause : request(1L, "full").clauses()) {
            assertEquals(1, html.split(clause.title(), -1).length - 1);
        }
    }

    @Test
    void rejectsMissingDisabledLegacyAndChangesOnlySelection() {
        assertThrows(BizException.class, () -> pdf.buildHtml(request(1L, "full")));
        template(schema, 0);
        assertThrows(BizException.class, () -> pdf.buildHtml(request(1L, "full")));
        template(null, 1);
        assertThrows(BizException.class, () -> pdf.buildHtml(request(1L, "full")));
        template(schema, 1);
        assertThrows(BizException.class, () -> pdf.buildHtml(request(1L, "changes")));
    }

    @Test
    void legacyOverloadAndChangesWarningRemain() {
        var old = new ContractPdfRequest("旧合同", null, null, null, "changes", request(null, "changes").clauses());
        assertNull(old.templateId());
        String html = pdf.buildHtml(old);
        assertTrue(html.contains("不是完整合同正文"));
        assertTrue(html.contains("已修订"));
        assertTrue(html.indexOf("其他约定") < html.indexOf("押金退还"));
        assertFalse(html.contains("模板草稿"));
        verifyNoInteractions(mapper);
    }

    @Test
    void validatesStrictSchemaAndPlaceholderWhitelist() {
        for (String json : List.of("{}", "{", "{\"sections\":[]}",
                schema.replace("{{parties}}", "{{rent}}"),
                schema.replace("{{parties}}", "{{parties"),
                schema.replace("租金,押金", "租金,,押金"),
                schema.replace("\"content\":\"不应替换用户正文\"", "\"content\":12"),
                schema.replace("\"title\":\"费用\"", "\"title\":\"\""),
                schema.replace("\"sections\"", "\"unknown\""))) {
            assertThrows(BizException.class, () -> templates.parse(json), json);
        }
        assertEquals(2, templates.parse(schema).size());
        assertEquals(1, templates.parse("{\"sections\":[{\"title\":\"标题\",\"keywords\":\"关键词\"}]}").size());
    }

    @Test
    void firstMatchingSectionWinsAndMissingContentHasVisiblePlaceholder() {
        template("{\"sections\":[{\"title\":\"首节\",\"keywords\":\"押金\"},"
                + "{\"title\":\"次节\",\"keywords\":\"押金\"}]}", 1);
        String html = pdf.buildHtml(request(1L, "full"));
        assertEquals(1, html.split("押金修订原文", -1).length - 1);
        assertTrue(html.contains("待填写"));
    }
}
