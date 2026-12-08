package com.contractradar.service;

import com.contractradar.common.BizException;
import com.contractradar.dto.ReportPdfNegotiation;
import com.contractradar.dto.ReportPdfRequest;
import com.contractradar.dto.ReportPdfRisk;
import com.openhtmltopdf.pdfboxout.PdfRendererBuilder;
import org.springframework.stereotype.Service;
import org.springframework.web.util.HtmlUtils;

import java.io.ByteArrayOutputStream;
import java.util.List;

@Service
public class ReportPdfService {

    public byte[] generate(ReportPdfRequest request) {
        String html = buildHtml(request);
        try (ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            PdfRendererBuilder builder = new PdfRendererBuilder();
            builder.useFastMode();
            builder.useFont(() -> ReportPdfService.class.getResourceAsStream("/fonts/NotoSansSC-Report.ttf"),
                    "NotoSansSC");
            builder.withHtmlContent(html, null);
            builder.toStream(output);
            builder.run();
            return output.toByteArray();
        } catch (Exception e) {
            throw new BizException("PDF 生成失败：" + e.getMessage());
        }
    }

    private String buildHtml(ReportPdfRequest request) {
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
        html.append("@page { size: A4; margin: 13mm 14mm 14mm 14mm;")
                .append("@bottom-center { content: \"合同雷达 · 租赁合同风险报告 · 第 \" counter(page) \" / \" counter(pages) \" 页\";")
                .append(" font-family: 'NotoSansSC'; font-size: 8pt; color: #8a9792; } }");
        html.append("* { box-sizing: border-box; }");
        html.append("body { font-family: 'NotoSansSC', sans-serif; color: #1c2a28; font-size: 8.6pt; line-height: 1.5; margin: 0; }");
        html.append(".hero { background: #123b36; color: #ffffff; padding: 16px 20px 13px; border-radius: 12px; margin-bottom: 10px; }");
        html.append(".eyebrow { font-size: 8pt; color: #d6e4df; letter-spacing: 1px; }");
        html.append("h1 { font-size: 20pt; margin: 6px 0 3px; font-weight: normal; }");
        html.append(".meta { font-size: 8pt; color: #c9d9d3; margin-bottom: 8px; }");
        html.append(".score-table { width: 100%; border-collapse: collapse; margin-top: 4px; }");
        html.append(".score-table td { width: 33.33%; padding: 5px 9px; border-left: 1px solid #3b625a; vertical-align: top; }");
        html.append(".score-table td:first-child { border-left: 0; padding-left: 0; }");
        html.append(".score-num { font-size: 19pt; color: #f6e7c8; line-height: 1.05; }");
        html.append(".score-label { font-size: 8pt; color: #b9cdc6; margin-top: 3px; }");
        html.append(".section-title { font-size: 12.5pt; color: #123b36; margin: 13px 0 6px; border-left: 4px solid #d6a14a; padding-left: 8px; }");
        html.append(".summary { background: #f6f3ec; border-radius: 9px; padding: 9px 12px; margin-bottom: 6px; line-height: 1.6; }");
        html.append(".pills { margin-top: 8px; }");
        html.append(".pill { display: inline-block; padding: 3px 8px; border-radius: 8px; font-size: 8pt; margin-right: 5px; }");
        html.append(".pill-high { color: #b23e31; background: #fbeae6; }");
        html.append(".pill-medium { color: #9a6420; background: #fbf1e1; }");
        html.append(".pill-low { color: #2f7d5b; background: #e9f4ed; }");
        html.append(".risk { border: 1px solid #e9e4d9; border-radius: 8px; padding: 7px 10px; margin-top: 6px; page-break-inside: avoid; }");
        html.append(".risk-high { border-left: 4px solid #c74f3f; }");
        html.append(".risk-medium { border-left: 4px solid #b6762a; }");
        html.append(".risk-low { border-left: 4px solid #2f7d5b; }");
        html.append(".risk-head { font-size: 7.5pt; color: #687874; margin-bottom: 4px; }");
        html.append(".risk-title { font-size: 11pt; color: #1c2a28; margin: 2px 0 4px; }");
        html.append(".risk-badge { display: inline-block; padding: 3px 8px; border-radius: 7px; font-size: 8pt; margin-right: 6px; }");
        html.append(".badge-high { color: #b23e31; background: #fbeae6; }");
        html.append(".badge-medium { color: #9a6420; background: #fbf1e1; }");
        html.append(".badge-low { color: #2f7d5b; background: #e9f4ed; }");
        html.append(".accepted { float: right; color: #2f7d5b; }");
        html.append(".block { background: #f8faf8; border-radius: 5px; padding: 4px 7px; margin-top: 3px; line-height: 1.48; }");
        html.append(".label { color: #687874; font-size: 7.5pt; }");
        html.append(".revised { background: #e9f4ed; border-radius: 5px; padding: 4px 7px; margin-top: 3px; line-height: 1.48; }");
        html.append(".revised .label { color: #2f7d5b; }");
        html.append("ul { margin: 2px 0 0 14px; padding: 0; }");
        html.append("li { margin: 1px 0; line-height: 1.42; font-size: 7.6pt; }");
        html.append(".empty { color: #9aa7a2; font-size: 9pt; }");
        html.append(".footer-note { margin-top: 14px; padding-top: 7px; border-top: 1px solid #e9e4d9; color: #8a9792; font-size: 7.5pt; line-height: 1.5; }");
        html.append(".level-table { width: 100%; border-collapse: separate; border-spacing: 7px 0; margin-top: 2px; }");
        html.append(".level-cell { width: 33.33%; background: #ffffff; border: 1px solid #e9e4d9; border-radius: 8px; padding: 9px 10px; vertical-align: top; }");
        html.append(".level-desc { color: #687874; font-size: 7.5pt; line-height: 1.5; margin-top: 5px; }");
        html.append(".page-break { page-break-before: always; }");
        html.append("</style></head><body>");

        html.append("<div class=\"hero\">");
        html.append("<div class=\"eyebrow\">CONTRACT RADAR · RENTAL RISK REPORT</div>");
        html.append("<h1>签前合同风险报告</h1>");
        html.append("<div class=\"meta\">").append(text(request.contractName())).append("　·　分析时间 ")
                .append(text(request.analyzedAt())).append("</div>");
        html.append("<table class=\"score-table\"><tr>");
        html.append("<td><div class=\"score-num\">").append(request.originalScore()).append("</div><div class=\"score-label\">初次安全分</div></td>");
        html.append("<td><div class=\"score-num\">").append(request.currentScore()).append("</div><div class=\"score-label\">修订估算安全分</div></td>");
        html.append("<td><div class=\"score-num\">").append(request.acceptedCount()).append("</div><div class=\"score-label\">已接受修改</div></td>");
        html.append("</tr></table></div>");

        html.append("<div class=\"section-title\">总体结论</div>");
        html.append("<div class=\"summary\">").append(text(request.summary())).append("<div class=\"pills\">");
        html.append("<span class=\"pill pill-high\">高风险 ").append(request.highCount()).append("</span>");
        html.append("<span class=\"pill pill-medium\">中风险 ").append(request.mediumCount()).append("</span>");
        html.append("<span class=\"pill pill-low\">低风险 ").append(request.lowCount()).append("</span>");
        html.append("</div></div>");

        html.append("<div class=\"section-title\">风险等级说明</div>");
        html.append("<table class=\"level-table\"><tr>");
        html.append("<td class=\"level-cell\"><span class=\"pill pill-high\">高风险</span><div class=\"level-desc\">可能造成较大经济损失，或双方权利义务明显不对等，建议优先谈判。</div></td>");
        html.append("<td class=\"level-cell\"><span class=\"pill pill-medium\">中风险</span><div class=\"level-desc\">条款表述不够明确，存在争议空间，建议补充或调整。</div></td>");
        html.append("<td class=\"level-cell\"><span class=\"pill pill-low\">低风险</span><div class=\"level-desc\">风险相对可控，但仍建议保留条款并留意履行细节。</div></td>");
        html.append("</tr></table>");
        html.append("<div class=\"page-break\"></div>");
        html.append("<div class=\"section-title\">风险清单</div>");
        List<ReportPdfRisk> risks = request.risks();
        if (risks == null || risks.isEmpty()) {
            html.append("<div class=\"empty\">暂无风险记录。</div>");
        } else {
            for (int i = 0; i < risks.size(); i++) {
                appendRisk(html, risks.get(i), i + 1);
            }
        }

        html.append("<div class=\"footer-note\">本报告由「合同雷达」生成，仅用于合同风险提示与谈判参考，不构成正式法律意见。"
                + "正式签约前，建议结合实际情况咨询专业律师。</div>");
        html.append("</body></html>");
        return html.toString();
    }

    private void appendRisk(StringBuilder html, ReportPdfRisk risk, int index) {
        String level = risk.level() == null ? "medium" : risk.level();
        String levelClass = "high".equals(level) ? "risk-high" : ("low".equals(level) ? "risk-low" : "risk-medium");
        String badgeClass = "high".equals(level) ? "badge-high" : ("low".equals(level) ? "badge-low" : "badge-medium");
        String levelLabel = "high".equals(level) ? "高风险" : ("low".equals(level) ? "低风险" : "中风险");

        html.append("<div class=\"risk ").append(levelClass).append("\">");
        html.append("<div class=\"risk-head\"><span class=\"risk-badge ").append(badgeClass).append("\">")
                .append(levelLabel).append("</span>")
                .append(text(risk.riskType())).append("　·　").append(text(risk.clauseTitle()));
        if (risk.accepted()) {
            html.append("<span class=\"accepted\">已接受修改</span>");
        }
        html.append("</div>");
        html.append("<div class=\"risk-title\">").append(index).append(". ").append(text(risk.title())).append("</div>");
        html.append("<div class=\"block\"><span class=\"label\">原条款</span><br/>")
                .append(text(risk.clauseText())).append("</div>");
        html.append("<div class=\"block\"><span class=\"label\">风险说明</span><br/>")
                .append(text(risk.reason())).append("</div>");
        html.append("<div class=\"block\"><span class=\"label\">可能后果</span><br/>")
                .append(text(risk.consequence())).append("</div>");
        html.append("<div class=\"revised\"><span class=\"label\">修改建议</span><br/>")
                .append(text(risk.suggestion()))
                .append("<br/><span class=\"label\">建议改为</span><br/>")
                .append(text(risk.revisedClause())).append("</div>");

        if (risk.legalBases() != null && !risk.legalBases().isEmpty()) {
            html.append("<div class=\"block\"><span class=\"label\">法律依据</span><ul>");
            for (String basis : risk.legalBases()) {
                html.append("<li>").append(text(basis)).append("</li>");
            }
            html.append("</ul></div>");
        }
        if (risk.negotiation() != null && !risk.negotiation().isEmpty()) {
            html.append("<div class=\"block\"><span class=\"label\">谈判话术</span><ul>");
            for (ReportPdfNegotiation script : risk.negotiation()) {
                html.append("<li>[").append(text(script.tone())).append("] ")
                        .append(text(script.text())).append("</li>");
            }
            html.append("</ul></div>");
        }
        html.append("</div>");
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
}
