package com.contractradar.service;

import com.contractradar.common.BizException;
import com.contractradar.dto.ContractPdfClause;
import com.contractradar.dto.ContractPdfRequest;
import com.openhtmltopdf.pdfboxout.PdfRendererBuilder;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;
import org.springframework.web.util.HtmlUtils;

import java.io.ByteArrayOutputStream;
import java.util.List;

@Service
public class ContractPdfService {
    private final com.contractradar.mapper.ContractTemplateMapper templateMapper;
    private final ExportTemplateService exportTemplates;

    public ContractPdfService(com.contractradar.mapper.ContractTemplateMapper templateMapper,
                              ExportTemplateService exportTemplates) {
        this.templateMapper = templateMapper;
        this.exportTemplates = exportTemplates;
    }

    public byte[] generate(ContractPdfRequest request) {
        if (request.clauses() == null || request.clauses().isEmpty()) {
            throw new BizException("没有可导出的合同条款");
        }
        String html = buildHtml(request);
        try (ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            PdfRendererBuilder builder = new PdfRendererBuilder();
            builder.useFastMode();
            builder.useFont(() -> ContractPdfService.class.getResourceAsStream("/fonts/NotoSansSC-Report.ttf"),
                    "NotoSansSC");
            builder.withHtmlContent(html, null);
            builder.toStream(output);
            builder.run();
            return output.toByteArray();
        } catch (Exception e) {
            throw new BizException("合同 PDF 生成失败：" + e.getMessage());
        }
    }

    String buildHtml(ContractPdfRequest request) {
        boolean changesOnly = "changes".equals(request.source());
        List<ExportTemplateService.Section> sections = null;
        if (request.templateId() != null) {
            if (changesOnly) {
                throw new BizException("修订条款清单不是完整合同，不可使用导出模板；仅包含已接受的修订条款");
            }
            var template = templateMapper.selectById(request.templateId());
            if (template == null || !Integer.valueOf(1).equals(template.getStatus())) {
                throw new BizException("导出模板不存在或已停用");
            }
            sections = exportTemplates.parse(template.getTemplateJson());
        }
        String title = changesOnly ? "合同修订条款清单" : safe(request.contractName(), "房屋租赁合同");
        StringBuilder html = new StringBuilder();
        html.append("<!DOCTYPE html [")
                .append("<!ENTITY ldquo \"&#8220;\">")
                .append("<!ENTITY rdquo \"&#8221;\">")
                .append("<!ENTITY lsquo \"&#8216;\">")
                .append("<!ENTITY rsquo \"&#8217;\">")
                .append("<!ENTITY hellip \"&#8230;\">")
                .append("<!ENTITY mdash \"&#8212;\">")
                .append("<!ENTITY ndash \"&#8211;\">")
                .append("<!ENTITY nbsp \"&#160;\">")
                .append("]><html lang=\"zh-CN\"><head><meta charset=\"UTF-8\"/>");
        html.append("<style>");
        String footer = changesOnly
                ? "合同修订条款清单 · 第 \" counter(page) \" / \" counter(pages) \" 页"
                : "第 \" counter(page) \" / \" counter(pages) \" 页";
        html.append("@page { size: A4; margin: 18mm 18mm 18mm 18mm;")
                .append("@bottom-center { content: \"").append(footer).append("\";")
                .append(" font-family: 'NotoSansSC'; font-size: 8pt; color: #8a9792; } }");
        html.append("* { box-sizing: border-box; }");
        html.append("body { font-family: 'NotoSansSC', sans-serif; color: #1c2a28; font-size: 10pt; line-height: 1.75; margin: 0; }");
        html.append(".doc-head { border-bottom: 2px solid #123b36; padding-bottom: 14px; margin-bottom: 18px; }");
        html.append(".brand { font-size: 8pt; color: #8a9792; letter-spacing: 1px; }");
        html.append(".title-row { margin-top: 8px; }");
        html.append("h1 { font-size: 22pt; font-weight: normal; margin: 0; display: inline; }");
        html.append(".badge { display: inline-block; margin-left: 8px; padding: 3px 8px; border-radius: 8px; font-size: 8pt; color: #2f7d5b; background: #e9f4ed; vertical-align: middle; }");
        html.append(".meta { margin-top: 8px; font-size: 9pt; color: #687874; }");
        html.append(".parties { background: #f6f3ec; border-radius: 8px; padding: 10px 13px; margin-bottom: 14px; line-height: 1.8; }");
        html.append(".parties div { margin: 2px 0; }");
        html.append(".notice { color: #8a6a2a; background: #fbf1e1; border-radius: 7px; padding: 8px 11px; font-size: 8.5pt; line-height: 1.6; margin-bottom: 12px; }");
        html.append(".clause { border-left: 3px solid #d8d2c6; padding: 3px 0 8px 12px; margin: 10px 0 14px; page-break-inside: avoid; }");
        html.append(".clause.changed { border-left-color: #2f7d5b; }");
        html.append(".clause-title { font-size: 11.5pt; color: #123b36; margin-bottom: 4px; }");
        html.append(".clause-title .changed-tag { font-size: 7.5pt; color: #2f7d5b; background: #e9f4ed; border-radius: 6px; padding: 2px 6px; margin-left: 6px; font-weight: normal; }");
        html.append(".clause-text { text-align: justify; line-height: 1.8; white-space: pre-wrap; }");
        html.append(".original { color: #8a9792; background: #f8faf8; border-radius: 6px; padding: 6px 9px; margin-bottom: 6px; font-size: 9pt; line-height: 1.6; }");
        html.append(".original .label { color: #9a6420; font-size: 7.5pt; }");
        html.append(".signature { margin-top: 42px; }");
        html.append(".signature p { margin: 14px 0; }");
        html.append(".footer-note { margin-top: 28px; padding-top: 9px; border-top: 1px solid #e9e4d9; color: #8a9792; font-size: 8pt; line-height: 1.6; }");
        html.append(".revision-note { margin-top: 8px; color: #8a9792; font-size: 8pt; line-height: 1.6; }");
        html.append("</style></head><body>");

        html.append("<div class=\"doc-head\">");
        if (changesOnly) {
            html.append("<div class=\"brand\">CONTRACT RADAR · REVISION SUMMARY</div>");
        }
        html.append("<div class=\"title-row\"><h1>").append(text(title)).append("</h1>");
        if (changesOnly) {
            html.append("<span class=\"badge\">修订条款清单</span>");
        }
        html.append("</div>");
        if (StringUtils.hasText(request.signedDate())) {
            html.append("<div class=\"meta\">签署日期：").append(text(request.signedDate())).append("</div>");
        }
        html.append("</div>");

        if (!changesOnly) {
            html.append("<div class=\"parties\">");
            if (StringUtils.hasText(request.parties())) {
                html.append("<div>").append(text(request.parties())).append("</div>");
            }
            if (StringUtils.hasText(request.address())) {
                html.append("<div>房屋地址：").append(text(request.address())).append("</div>");
            }
            html.append("</div>");
        } else {
            html.append("<div class=\"notice\">当前合同由文件解析生成，系统未保存完整合同条款。本文件只包含已接受的修订条款，不是完整合同正文。</div>");
            if (StringUtils.hasText(request.contractName())) {
                html.append("<div class=\"meta\">原合同：").append(text(request.contractName())).append("</div>");
            }
        }

        if (sections == null) {
            for (ContractPdfClause clause : request.clauses()) {
                appendClause(html, clause, changesOnly);
            }
        } else {
            appendStructuredClauses(html, request, sections);
        }

        if (!changesOnly) {
            html.append("<div class=\"signature\">");
            html.append("<p>甲方签字：____________________　　日期：______年____月____日</p>");
            html.append("<p>乙方签字：____________________　　日期：______年____月____日</p>");
            html.append("</div>");
        }

        html.append("</body></html>");
        return html.toString();
    }

    private void appendStructuredClauses(StringBuilder html, ContractPdfRequest request,
                                         List<ExportTemplateService.Section> sections) {
        List<List<ContractPdfClause>> groups = new java.util.ArrayList<>();
        for (int i = 0; i < sections.size(); i++) groups.add(new java.util.ArrayList<>());
        List<ContractPdfClause> unmatched = new java.util.ArrayList<>();
        for (ContractPdfClause clause : request.clauses()) {
            int match = -1;
            for (int i = 0; i < sections.size(); i++) {
                String title = clause.title() == null ? "" : clause.title();
                if (sections.get(i).keywords().stream().anyMatch(title::contains)) {
                    match = i;
                    break;
                }
            }
            if (match < 0) unmatched.add(clause);
            else groups.get(match).add(clause);
        }
        for (int i = 0; i < sections.size(); i++) {
            var section = sections.get(i);
            html.append("<h2>").append(text(exportTemplates.render(section.title(), request))).append("</h2>");
            if (!groups.get(i).isEmpty()) {
                for (ContractPdfClause clause : groups.get(i)) appendClause(html, clause, false);
            } else {
                html.append("<div class=\"notice\">模板草稿（待确认）：未匹配原合同条款，以下内容须双方核实确认，不代表已接受的修订。</div>");
                String draft = StringUtils.hasText(section.content())
                        ? exportTemplates.render(section.content(), request) : "待填写";
                html.append("<div class=\"clause-text\">").append(text(draft)).append("</div>");
            }
        }
        if (!unmatched.isEmpty()) {
            html.append("<h2>剩余条款</h2>");
            for (ContractPdfClause clause : unmatched) appendClause(html, clause, false);
        }
    }

    private void appendClause(StringBuilder html, ContractPdfClause clause, boolean changesOnly) {
        boolean showChanged = changesOnly && clause.changed();
        html.append("<div class=\"clause").append(showChanged ? " changed" : "").append("\">");
        html.append("<div class=\"clause-title\">").append(text(clause.title()));
        if (showChanged) html.append("<span class=\"changed-tag\">已修订</span>");
        html.append("</div><div class=\"clause-text\">").append(text(clause.text())).append("</div></div>");
    }

    private String text(String value) {
        String safe = HtmlUtils.htmlEscape(value == null ? "" : value);
        safe = safe.replace("\u201c", "&#8220;")
                .replace("\u201d", "&#8221;")
                .replace("\u2018", "&#8216;")
                .replace("\u2019", "&#8217;")
                .replace("\u2026", "&#8230;")
                .replace("\u2014", "&#8212;")
                .replace("\u2013", "&#8211;");
        return safe.replace("\n", "<br/>");
    }

    private String safe(String value, String fallback) {
        return StringUtils.hasText(value) ? value : fallback;
    }
}
