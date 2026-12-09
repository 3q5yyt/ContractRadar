package com.contractradar;

import com.contractradar.dto.ContractPdfClause;
import com.contractradar.dto.ContractPdfRequest;
import com.contractradar.dto.ReportPdfNegotiation;
import com.contractradar.dto.ReportPdfRequest;
import com.contractradar.dto.ReportPdfRisk;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.List;

import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class PdfApiTest extends ApiTestSupport {

    private ReportPdfRequest reportRequest() {
        ReportPdfRisk risk = new ReportPdfRisk(
                "high",
                "押金与租金",
                "自动化测试风险",
                "第五条 押金退还",
                "租赁期满后押金不予退还。",
                "押金一律不退，未区分实际损失。",
                "可能损失全部押金。",
                "改为扣除实际损失后退还。",
                "押金在扣除实际损失后返还。",
                true,
                List.of("《中华人民共和国民法典》第五百八十五条：约定的违约金过分高于造成的损失的，可以请求适当减少。"),
                List.of(new ReportPdfNegotiation("温和", "能否改为扣除实际损失后退还？"))
        );
        return new ReportPdfRequest(
                "自动化测试租房合同",
                "2026-12-09 12:00",
                40,
                70,
                1,
                0,
                0,
                "自动化测试报告摘要。",
                1,
                List.of(risk)
        );
    }

    @Test
    void reportPdfIsValidAndContainsPages() throws Exception {
        String token = registerAndLogin(uniqueUsername());
        MvcResult result = mockMvc.perform(post("/api/client/reports/pdf")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(reportRequest())))
                .andExpect(status().isOk())
                .andReturn();

        Assertions.assertEquals(MediaType.APPLICATION_PDF_VALUE, result.getResponse().getContentType());
        byte[] pdf = result.getResponse().getContentAsByteArray();
        Assertions.assertTrue(pdf.length > 1000);
        Assertions.assertArrayEquals("%PDF".getBytes(StandardCharsets.US_ASCII), Arrays.copyOf(pdf, 4));
    }

    @Test
    void revisedContractPdfIsValid() throws Exception {
        String token = registerAndLogin(uniqueUsername());
        ContractPdfRequest request = new ContractPdfRequest(
                "自动化测试租房合同",
                "甲方：测试房东    乙方：测试租客",
                "北京市朝阳区测试路 1 号",
                "2026-12-09",
                "full",
                List.of(
                        new ContractPdfClause("第一条 房屋基本情况", "房屋位于北京市朝阳区。", false, ""),
                        new ContractPdfClause("第五条 押金退还", "押金在扣除实际损失后返还。", true,
                                "押金一律不予退还。")
                )
        );

        MvcResult result = mockMvc.perform(post("/api/client/contracts/revised/pdf")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isOk())
                .andReturn();

        byte[] pdf = result.getResponse().getContentAsByteArray();
        Assertions.assertTrue(pdf.length > 1000);
        Assertions.assertArrayEquals("%PDF".getBytes(StandardCharsets.US_ASCII), Arrays.copyOf(pdf, 4));
    }

    @Test
    void pdfEndpointsRequireAuthentication() throws Exception {
        mockMvc.perform(post("/api/client/reports/pdf")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(reportRequest())))
                .andExpect(status().isUnauthorized());
    }
}
