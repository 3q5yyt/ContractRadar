package com.contractradar.service;

import com.contractradar.common.BizException;
import com.contractradar.dto.ReportPdfNegotiation;
import com.contractradar.dto.ReportPdfRequest;
import com.contractradar.dto.ReportPdfRisk;
import com.openhtmltopdf.pdfboxout.PdfRendererBuilder;
import org.springframework.stereotype.Service;
import org.springframework.web.util.HtmlUtils;

import java.io.ByteArrayOutputStream;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;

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
        List<ReportPdfRisk> risks = sortedRisks(request.risks());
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
        appendStyles(html);
        html.append("</head><body>");

        appendHeader(html, request);
        appendSummary(html, request, risks);
        appendDistribution(html, request, risks);
        appendRiskList(html, risks);
        appendAppendix(html, risks);
        html.append("</body></html>");
        return html.toString();
    }

    private void appendStyles(StringBuilder html) {
        html.append("<style>");
        html.append("@page { size: A4; margin: 18mm 14mm 16mm 14mm;")
                .append("@top-left { content: \"合同雷达 · 租赁合同风险报告\"; font-family: 'NotoSansSC';")
                .append(" font-size: 7.5pt; color: #8a9792; }")
                .append("@top-right { content: \"内部审查参考\"; font-family: 'NotoSansSC';")
                .append(" font-size: 7.5pt; color: #8a9792; }")
                .append("@bottom-left { content: \"本报告不构成正式法律意见\"; font-family: 'NotoSansSC';")
                .append(" font-size: 7.5pt; color: #9aa7a2; }")
                .append("@bottom-right { content: \"第 \" counter(page) \" / \" counter(pages) \" 页\";")
                .append(" font-family: 'NotoSansSC'; font-size: 7.5pt; color: #9aa7a2; } }");
        html.append("* { box-sizing: border-box; }");
        html.append("body { font-family: 'NotoSansSC', sans-serif; color: #1c2a28; font-size: 8.4pt; line-height: 1.55; margin: 0; }");
        html.append(".brand-table { width: 100%; border-collapse: collapse; margin-bottom: 8px; }");
        html.append(".brand-table td { vertical-align: bottom; }");
        html.append(".brand { font-size: 9pt; color: #123b36; letter-spacing: 2px; font-weight: bold; }");
        html.append(".brand-sub { font-size: 7.5pt; color: #8a9792; margin-top: 2px; }");
        html.append(".doc-right { text-align: right; }");
        html.append(".report-no { font-size: 7.5pt; color: #687874; }");
        html.append(".doc-date { font-size: 7.5pt; color: #9aa7a2; margin-top: 2px; }");
        html.append(".hero { background: #123b36; color: #ffffff; padding: 20px 22px 17px; border-radius: 14px; margin-bottom: 9px; }");
        html.append(".eyebrow { font-size: 7.5pt; color: #c9d9d3; letter-spacing: 1.6px; }");
        html.append(".hero-title { font-size: 20pt; margin: 7px 0 4px; font-weight: normal; }");
        html.append(".contract-name { font-size: 11pt; color: #f6e7c8; margin-bottom: 14px; }");
        html.append(".score-grid { width: 100%; border-collapse: separate; border-spacing: 8px 0; margin-left: -8px; }");
        html.append(".score-cell { width: 33.33%; background: #1e554d; border: 1px solid #3b625a; border-radius: 9px; padding: 9px 11px; vertical-align: top; }");
        html.append(".score-num { font-size: 20pt; line-height: 1.05; }");
        html.append(".score-green { color: #a9dec0; }");
        html.append(".score-amber { color: #f5d19a; }");
        html.append(".score-red { color: #ffb4a8; }");
        html.append(".score-label { font-size: 7.5pt; color: #b9cdc6; margin-top: 4px; }");
        html.append(".score-state { font-size: 8pt; color: #f6e7c8; margin-top: 2px; }");
        html.append(".toc { width: 100%; border-collapse: separate; border-spacing: 6px 0; margin: 7px -6px 2px; }");
        html.append(".toc td { width: 25%; background: #f6f3ec; border: 1px solid #e9e4d9; border-radius: 8px; padding: 8px 9px; font-size: 8pt; color: #1c2a28; vertical-align: middle; }");
        html.append(".toc-num { color: #b6762a; font-size: 8pt; margin-right: 5px; }");
        html.append(".section-title { font-size: 13pt; color: #123b36; margin: 17px 0 8px; border-left: 4px solid #d6a14a; padding-left: 9px; page-break-after: avoid; }");
        html.append(".section-num { color: #b6762a; font-size: 9pt; margin-right: 6px; }");
        html.append(".section-count { float: right; font-size: 8pt; color: #687874; margin-top: 5px; }");
        html.append(".summary { background: #f6f3ec; border-radius: 9px; padding: 11px 13px; line-height: 1.7; page-break-inside: avoid; }");
        html.append(".metric-table { width: 100%; border-collapse: separate; border-spacing: 8px 0; margin: 9px -8px 0; }");
        html.append(".metric-cell { width: 33.33%; border: 1px solid #e9e4d9; border-radius: 8px; padding: 9px 11px; vertical-align: top; background: #ffffff; }");
        html.append(".metric-num { font-size: 16pt; line-height: 1.1; }");
        html.append(".metric-label { font-size: 7.5pt; color: #687874; margin-top: 3px; }");
        html.append(".note { font-size: 7.5pt; color: #8a9792; margin-top: 6px; line-height: 1.5; }");
        html.append(".bar-table { width: 100%; border-collapse: collapse; height: 13px; margin-top: 9px; }");
        html.append(".bar-table td { height: 13px; padding: 0; font-size: 0; }");
        html.append(".bar-high { background: #c74f3f; }");
        html.append(".bar-medium { background: #d6a14a; }");
        html.append(".bar-low { background: #2f7d5b; }");
        html.append(".bar-empty { background: #e9e4d9; }");
        html.append(".legend { margin-top: 6px; font-size: 7.5pt; color: #687874; }");
        html.append(".legend span { margin-right: 13px; }");
        html.append(".dot { display: inline-block; width: 6px; height: 6px; border-radius: 3px; margin-right: 3px; }");
        html.append(".priority { background: #f8faf8; border: 1px solid #e9e4d9; border-radius: 9px; padding: 10px 13px; margin-top: 10px; page-break-inside: avoid; }");
        html.append(".priority-title { font-size: 9pt; color: #123b36; margin-bottom: 5px; }");
        html.append(".priority ol { margin: 0 0 0 15px; padding: 0; }");
        html.append(".priority li { font-size: 7.8pt; line-height: 1.55; margin: 2px 0; }");
        html.append(".level-table { width: 100%; border-collapse: separate; border-spacing: 7px 0; margin-top: 10px; page-break-inside: avoid; }");
        html.append(".level-cell { width: 33.33%; background: #ffffff; border: 1px solid #e9e4d9; border-radius: 8px; padding: 8px 10px; vertical-align: top; }");
        html.append(".level-title { font-size: 8pt; font-weight: bold; }");
        html.append(".level-desc { color: #687874; font-size: 7.3pt; line-height: 1.5; margin-top: 4px; }");
        html.append(".guide { background: #f8faf8; border: 1px solid #e9e4d9; border-radius: 9px; padding: 10px 12px; margin-top: 11px; page-break-inside: avoid; }");
        html.append(".guide-title { font-size: 9pt; color: #123b36; margin-bottom: 6px; }");
        html.append(".guide-table { width: 100%; border-collapse: collapse; }");
        html.append(".guide-table td { width: 33.33%; vertical-align: top; padding-right: 10px; font-size: 7.3pt; color: #687874; line-height: 1.5; }");
        html.append(".guide-table b { color: #1c2a28; font-size: 7.8pt; }");
        html.append(".risk { border: 1px solid #e9e4d9; border-radius: 9px; padding: 9px 11px; margin-top: 8px; page-break-inside: avoid; }");
        html.append(".risk-core { page-break-inside: avoid; }");
        html.append(".risk-high { border-left: 4px solid #c74f3f; }");
        html.append(".risk-medium { border-left: 4px solid #b6762a; }");
        html.append(".risk-low { border-left: 4px solid #2f7d5b; }");
        html.append(".risk-head-table { width: 100%; border-collapse: collapse; page-break-after: avoid; }");
        html.append(".risk-head-table td { vertical-align: middle; }");
        html.append(".risk-status { text-align: right; font-size: 7.5pt; color: #2f7d5b; }");
        html.append(".risk-badge { display: inline-block; padding: 2px 7px; border-radius: 6px; font-size: 7.5pt; margin-right: 5px; }");
        html.append(".badge-high { color: #b23e31; background: #fbeae6; }");
        html.append(".badge-medium { color: #9a6420; background: #fbf1e1; }");
        html.append(".badge-low { color: #2f7d5b; background: #e9f4ed; }");
        html.append(".risk-type { color: #687874; font-size: 7.5pt; }");
        html.append(".clause-name { color: #687874; font-size: 7.5pt; margin-left: 6px; }");
        html.append(".risk-title { font-size: 10.8pt; color: #1c2a28; margin: 5px 0 6px; page-break-after: avoid; }");
        html.append(".compare-table, .two-table { width: 100%; border-collapse: collapse; page-break-inside: avoid; }");
        html.append(".compare-table td, .two-table td { vertical-align: top; padding: 6px 8px; border: 1px solid #edf0ed; }");
        html.append(".cell-old { width: 50%; background: #fbf8f3; }");
        html.append(".cell-new { width: 50%; background: #eef7f1; }");
        html.append(".two-table .cell-reason { width: 50%; background: #f8faf8; }");
        html.append(".two-table .cell-result { width: 50%; background: #f8faf8; }");
        html.append(".label { color: #687874; font-size: 7.3pt; margin-bottom: 3px; }");
        html.append(".body-text { font-size: 8pt; line-height: 1.55; }");
        html.append(".advice { background: #e9f4ed; border-radius: 6px; padding: 6px 8px; margin-top: 5px; page-break-inside: avoid; }");
        html.append(".advice .body-text { color: #1f5f45; }");
        html.append(".block { background: #f8faf8; border-radius: 6px; padding: 6px 8px; margin-top: 5px; }");
        html.append("ul { margin: 2px 0 0 14px; padding: 0; }");
        html.append("li { margin: 1px 0; line-height: 1.5; font-size: 7.6pt; }");
        html.append(".empty { color: #9aa7a2; font-size: 9pt; padding: 8px 0; }");
        html.append(".law-list { margin: 0 0 0 16px; padding: 0; }");
        html.append(".law-list li { font-size: 7.4pt; line-height: 1.45; margin: 1px 0; }");
        html.append(".disclaimer { background: #f6f3ec; border-left: 3px solid #d6a14a; border-radius: 6px; padding: 8px 10px; margin-top: 8px; color: #687874; font-size: 7.4pt; line-height: 1.5; page-break-inside: avoid; }");
        html.append("</style>");
    }

    private void appendHeader(StringBuilder html, ReportPdfRequest request) {
        html.append("<table class=\"brand-table\"><tr><td>")
                .append("<div class=\"brand\">合同雷达</div>")
                .append("<div class=\"brand-sub\">HarmonyOS 租房合同风险审查</div>")
                .append("</td><td class=\"doc-right\">")
                .append("<div class=\"report-no\">报告编号 ").append(reportNo(request.analyzedAt())).append("</div>")
                .append("<div class=\"doc-date\">分析时间 ").append(text(request.analyzedAt())).append("</div>")
                .append("</td></tr></table>");

        html.append("<div class=\"hero\">");
        html.append("<div class=\"eyebrow\">PRE-SIGNING CONTRACT REVIEW</div>");
        html.append("<div class=\"hero-title\">签约前风险审查报告</div>");
        html.append("<div class=\"contract-name\">").append(text(request.contractName())).append("</div>");
        html.append("<table class=\"score-grid\"><tr>");
        appendScoreCell(html, request.originalScore(), "初次安全分");
        appendScoreCell(html, request.currentScore(), "修订估算安全分");
        html.append("<td class=\"score-cell\"><div class=\"score-num\">").append(request.acceptedCount())
                .append("</div><div class=\"score-label\">已接受修改</div>")
                .append("<div class=\"score-state\">条</div></td>");
        html.append("</tr></table></div>");

        html.append("<table class=\"toc\"><tr>");
        html.append("<td><span class=\"toc-num\">01</span>总体结论</td>");
        html.append("<td><span class=\"toc-num\">02</span>风险分布</td>");
        html.append("<td><span class=\"toc-num\">03</span>逐条风险清单</td>");
        html.append("<td><span class=\"toc-num\">04</span>法律依据与声明</td>");
        html.append("</tr></table>");
    }

    private void appendScoreCell(StringBuilder html, int score, String label) {
        String tone = score >= 70 ? "score-green" : (score >= 40 ? "score-amber" : "score-red");
        html.append("<td class=\"score-cell\"><div class=\"score-num ").append(tone).append("\">")
                .append(score).append("</div><div class=\"score-label\">").append(label).append("</div>")
                .append("<div class=\"score-state\">").append(scoreLabel(score)).append("</div></td>");
    }

    private void appendSummary(StringBuilder html, ReportPdfRequest request, List<ReportPdfRisk> risks) {
        html.append("<div class=\"section-title\"><span class=\"section-num\">01</span>总体结论</div>");
        html.append("<div class=\"summary\">").append(text(request.summary())).append("</div>");
        html.append("<table class=\"metric-table\"><tr>");
        appendMetricCell(html, request.highCount(), "高风险", "优先协商");
        appendMetricCell(html, request.mediumCount(), "中风险", "建议补充");
        appendMetricCell(html, request.lowCount(), "低风险", "留意履行");
        html.append("</tr></table>");
        html.append("<div class=\"note\">安全分越高越安全。修订估算按已接受的修改建议计算，不等于重新审查修订版合同的结果。</div>");
    }

    private void appendMetricCell(StringBuilder html, int count, String label, String hint) {
        html.append("<td class=\"metric-cell\"><div class=\"metric-num\">").append(count)
                .append("</div><div class=\"metric-label\">").append(label).append(" · ").append(hint)
                .append("</div></td>");
    }

    private void appendDistribution(StringBuilder html, ReportPdfRequest request, List<ReportPdfRisk> risks) {
        int high = Math.max(0, request.highCount());
        int medium = Math.max(0, request.mediumCount());
        int low = Math.max(0, request.lowCount());
        int total = high + medium + low;

        html.append("<div class=\"section-title\"><span class=\"section-num\">02</span>风险分布与优先处理</div>");
        html.append("<table class=\"bar-table\"><tr>");
        if (total == 0) {
            html.append("<td class=\"bar-empty\" style=\"width: 100%\"></td>");
        } else {
            html.append("<td class=\"bar-high\" style=\"width: ").append(percent(high, total)).append("%\"></td>");
            html.append("<td class=\"bar-medium\" style=\"width: ").append(percent(medium, total)).append("%\"></td>");
            html.append("<td class=\"bar-low\" style=\"width: ").append(percent(low, total)).append("%\"></td>");
        }
        html.append("</tr></table>");
        html.append("<div class=\"legend\">")
                .append("<span><i class=\"dot bar-high\"></i>高风险 ").append(high).append("</span>")
                .append("<span><i class=\"dot bar-medium\"></i>中风险 ").append(medium).append("</span>")
                .append("<span><i class=\"dot bar-low\"></i>低风险 ").append(low).append("</span>")
                .append("</div>");

        html.append("<div class=\"priority\"><div class=\"priority-title\">优先处理建议</div><ol>");
        if (risks.isEmpty()) {
            html.append("<li>未发现需要协商的实质风险条款。</li>");
        } else {
            int count = Math.min(3, risks.size());
            for (int i = 0; i < count; i++) {
                ReportPdfRisk risk = risks.get(i);
                html.append("<li>").append(text(risk.title()));
                if (risk.clauseTitle() != null && !risk.clauseTitle().isBlank()) {
                    html.append("（").append(text(risk.clauseTitle())).append("）");
                }
                html.append("</li>");
            }
        }
        html.append("</ol></div>");

        html.append("<table class=\"level-table\"><tr>");
        html.append("<td class=\"level-cell\"><div class=\"level-title\" style=\"color:#b23e31\">高风险</div>")
                .append("<div class=\"level-desc\">可能造成较大经济损失，或双方权利义务明显不对等，建议优先谈判。</div></td>");
        html.append("<td class=\"level-cell\"><div class=\"level-title\" style=\"color:#9a6420\">中风险</div>")
                .append("<div class=\"level-desc\">条款表述不够明确，存在争议空间，建议补充或调整。</div></td>");
        html.append("<td class=\"level-cell\"><div class=\"level-title\" style=\"color:#2f7d5b\">低风险</div>")
                .append("<div class=\"level-desc\">风险相对可控，但仍建议保留条款并留意履行细节。</div></td>");
        html.append("</tr></table>");

        html.append("<div class=\"guide\"><div class=\"guide-title\">报告使用建议</div>");
        html.append("<table class=\"guide-table\"><tr>");
        html.append("<td><b>1. 先协商高风险</b><br/>优先处理押金、违约金、维修等可能造成较大损失的条款。</td>");
        html.append("<td><b>2. 对照建议修改</b><br/>将“建议改为”的内容与房东确认后写入合同副本。</td>");
        html.append("<td><b>3. 保留沟通记录</b><br/>使用谈判话术沟通，并保留书面确认和付款凭证。</td>");
        html.append("</tr></table></div>");
    }

    private void appendRiskList(StringBuilder html, List<ReportPdfRisk> risks) {
        html.append("<div class=\"section-title\"><span class=\"section-num\">03</span>逐条风险清单");
        html.append("<span class=\"section-count\">共 ").append(risks.size()).append(" 条 · 按风险等级排序</span></div>");
        if (risks.isEmpty()) {
            html.append("<div class=\"empty\">未发现需要提示的风险条款。</div>");
            return;
        }
        for (int i = 0; i < risks.size(); i++) {
            appendRisk(html, risks.get(i), i + 1);
        }
    }

    private void appendRisk(StringBuilder html, ReportPdfRisk risk, int index) {
        String level = risk.level() == null ? "medium" : risk.level();
        String levelClass = "high".equals(level) ? "risk-high" : ("low".equals(level) ? "risk-low" : "risk-medium");
        String badgeClass = "high".equals(level) ? "badge-high" : ("low".equals(level) ? "badge-low" : "badge-medium");
        String levelLabel = "high".equals(level) ? "高风险" : ("low".equals(level) ? "低风险" : "中风险");

        html.append("<div class=\"risk ").append(levelClass).append("\">");
        html.append("<div class=\"risk-core\">");
        html.append("<table class=\"risk-head-table\"><tr><td>")
                .append("<span class=\"risk-badge ").append(badgeClass).append("\">").append(levelLabel).append("</span>")
                .append("<span class=\"risk-type\">").append(text(risk.riskType())).append("</span>")
                .append("<span class=\"clause-name\">").append(text(risk.clauseTitle())).append("</span>")
                .append("</td><td class=\"risk-status\">")
                .append(risk.accepted() ? "已接受修改" : "待协商")
                .append("</td></tr></table>");
        html.append("<div class=\"risk-title\">").append(index).append(". ").append(text(risk.title())).append("</div>");

        html.append("<table class=\"compare-table\"><tr>");
        html.append("<td class=\"cell-old\"><div class=\"label\">原条款</div><div class=\"body-text\">")
                .append(text(risk.clauseText())).append("</div></td>");
        html.append("<td class=\"cell-new\"><div class=\"label\">建议改为</div><div class=\"body-text\">")
                .append(text(risk.revisedClause())).append("</div></td>");
        html.append("</tr></table>");

        html.append("<table class=\"two-table\"><tr>");
        html.append("<td class=\"cell-reason\"><div class=\"label\">风险说明</div><div class=\"body-text\">")
                .append(text(risk.reason())).append("</div></td>");
        html.append("<td class=\"cell-result\"><div class=\"label\">可能后果</div><div class=\"body-text\">")
                .append(text(risk.consequence())).append("</div></td>");
        html.append("</tr></table>");

        html.append("<div class=\"advice\"><div class=\"label\">修改建议</div><div class=\"body-text\">")
                .append(text(risk.suggestion())).append("</div></div>");
        html.append("</div>");

        if (risk.legalBases() != null && !risk.legalBases().isEmpty()) {
            html.append("<div class=\"block\"><div class=\"label\">法律依据</div><ul>");
            for (String basis : risk.legalBases()) {
                html.append("<li>").append(text(basis)).append("</li>");
            }
            html.append("</ul></div>");
        }
        if (risk.negotiation() != null && !risk.negotiation().isEmpty()) {
            html.append("<div class=\"block\"><div class=\"label\">谈判话术</div><ul>");
            for (ReportPdfNegotiation script : risk.negotiation()) {
                html.append("<li>[").append(text(script.tone())).append("] ")
                        .append(text(script.text())).append("</li>");
            }
            html.append("</ul></div>");
        }
        html.append("</div>");
    }

    private void appendAppendix(StringBuilder html, List<ReportPdfRisk> risks) {
        Set<String> legalBases = new LinkedHashSet<>();
        if (risks != null) {
            for (ReportPdfRisk risk : risks) {
                if (risk.legalBases() != null) {
                    legalBases.addAll(risk.legalBases());
                }
            }
        }
        html.append("<div class=\"section-title\"><span class=\"section-num\">04</span>法律依据与声明</div>");
        if (legalBases.isEmpty()) {
            html.append("<div class=\"empty\">本报告未引用具体法条，请结合合同实际情况核对。</div>");
        } else {
            html.append("<ol class=\"law-list\">");
            for (String basis : legalBases) {
                html.append("<li>").append(text(basis)).append("</li>");
            }
            html.append("</ol>");
        }
        html.append("<div class=\"disclaimer\"><b>免责声明：</b>本报告由「合同雷达」自动生成，仅供风险提示与谈判参考，不构成正式法律意见。"
                + "正式签约前请结合实际情况咨询专业律师。</div>");
    }

    private List<ReportPdfRisk> sortedRisks(List<ReportPdfRisk> risks) {
        List<ReportPdfRisk> sorted = new ArrayList<>();
        if (risks != null) {
            sorted.addAll(risks);
        }
        sorted.sort(Comparator.comparingInt((ReportPdfRisk risk) -> levelWeight(risk.level())).reversed());
        return sorted;
    }

    private int levelWeight(String level) {
        if ("high".equals(level)) {
            return 3;
        }
        if ("low".equals(level)) {
            return 1;
        }
        return 2;
    }

    private int percent(int part, int total) {
        if (total <= 0) {
            return 0;
        }
        return (int) Math.round(part * 100.0 / total);
    }

    private String scoreLabel(int score) {
        if (score >= 70) {
            return "相对安全";
        }
        if (score >= 40) {
            return "需要留意";
        }
        return "风险偏高";
    }

    private String reportNo(String analyzedAt) {
        if (analyzedAt == null) {
            return "CR-DRAFT";
        }
        String digits = analyzedAt.replaceAll("[^0-9]", "");
        if (digits.length() >= 12) {
            return "CR-" + digits.substring(0, 8) + "-" + digits.substring(8, 12);
        }
        if (digits.length() >= 8) {
            return "CR-" + digits.substring(0, 8);
        }
        return "CR-DRAFT";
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
