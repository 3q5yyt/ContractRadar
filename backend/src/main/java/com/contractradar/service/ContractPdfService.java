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

    private String buildHtml(ContractPdfRequest request) {
        boolean changesOnly = "changes".equals(request.source());
        String title = changesOnly ? "合同修订条款汇总" : safe(request.contractName(), "房屋租赁合同");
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
        html.append("@page { size: A4; margin: 18mm 18mm 18mm 18mm;")
                .append("@bottom-center { content: \"合同雷达 · 修订版合同 · 第 \" counter(page) \" / \" counter(pages) \" 页\";")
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
        html.append(".clause-text { text-align: justify; line-height: 1.8; }");
        html.append(".original { color: #8a9792; background: #f8faf8; border-radius: 6px; padding: 6px 9px; margin-bottom: 6px; font-size: 9pt; line-height: 1.6; }");
        html.append(".original .label { color: #9a6420; font-size: 7.5pt; }");
        html.append(".signature { margin-top: 42px; }");
        html.append(".signature p { margin: 14px 0; }");
        html.append(".footer-note { margin-top: 28px; padding-top: 9px; border-top: 1px solid #e9e4d9; color: #8a9792; font-size: 8pt; line-height: 1.6; }");
        html.append(".revision-note { margin-top: 8px; color: #8a9792; font-size: 8pt; line-height: 1.6; }");
        html.append("</style></head><body>");

        html.append("<div class=\"doc-head\"><div class=\"brand\">CONTRACT RADAR · REVISED COPY</div>");
        html.append("<div class=\"title-row\"><h1>").append(text(title)).append("</h1>");
        html.append("<span class=\"badge\">").append(changesOnly ? "修订条款汇总" : "修订版").append("</span></div>");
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
            html.append("<div class=\"revision-note\">本文件根据已接受的修改建议生成，仅用于签约前沟通和条款核对，不构成正式法律意见。</div>");
        } else {
            html.append("<div class=\"notice\">当前合同由文件解析生成，系统未保存完整合同条款。本文件只包含已接受的修订条款，不是完整合同正文。</div>");
            if (StringUtils.hasText(request.contractName())) {
                html.append("<div class=\"meta\">原合同：").append(text(request.contractName())).append("</div>");
            }
        }

        List<ContractPdfClause> clauses = request.clauses();
        for (int i = 0; i < clauses.size(); i++) {
            ContractPdfClause clause = clauses.get(i);
            html.append("<div class=\"clause").append(clause.changed() ? " changed" : "").append("\">");
            html.append("<div class=\"clause-title\">").append(text(clause.title()));
            if (clause.changed()) {
                html.append("<span class=\"changed-tag\">已修订</span>");
            }
            html.append("</div>");
            if (changesOnly && StringUtils.hasText(clause.originalText())) {
                html.append("<div class=\"original\"><span class=\"label\">原条款</span><br/>")
                        .append(text(clause.originalText())).append("</div>");
            }
            html.append("<div class=\"clause-text\">").append(text(clause.text())).append("</div>");
            html.append("</div>");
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
