package com.contractradar;

import com.contractradar.dto.ContractPdfClause;
import com.contractradar.dto.ContractPdfRequest;
import com.fasterxml.jackson.databind.JsonNode;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.text.PDFTextStripper;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class ExportTemplateApiTest extends ApiTestSupport {
    private final String schema = """
            {"sections":[{"title":"费用优先","keywords":"押金,租金","content":"不得替换修订条款"},
            {"title":"补充信息","keywords":"补充信息","content":"{{parties}} / {{address}}"}]}
            """;

    private JsonNode create(String token, String json) throws Exception {
        String body = mockMvc.perform(post("/api/admin/templates").header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON).content(objectMapper.writeValueAsString(Map.of(
                                "name", "测试结构" + System.nanoTime(), "content", "旧版正文保持", "templateJson", json))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return objectMapper.readTree(body).path("data");
    }

    private ContractPdfRequest request(Long id, String source) {
        return new ContractPdfRequest("测试合同", "", "", null, source, List.of(
                new ContractPdfClause("其他约定", "OTHER_REVISED <keep>& intact", true, "old"),
                new ContractPdfClause("押金退还", "DEPOSIT_REVISED original words", true, "old")
        ), id);
    }

    @Test
    void adminCreateClientSelectExportAndDisable() throws Exception {
        String admin = adminLogin();
        String client = registerAndLogin(uniqueUsername());
        JsonNode created = create(admin, schema);
        long id = created.path("id").asLong();
        assertEquals(schema, created.path("templateJson").asText());
        assertEquals("旧版正文保持", created.path("content").asText());
        String available = mockMvc.perform(get("/api/client/templates").header("Authorization", bearer(client)))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertTrue(available.contains("templateJson"));
        byte[] bytes = mockMvc.perform(post("/api/client/contracts/revised/pdf").header("Authorization", bearer(client))
                        .contentType(APPLICATION_JSON).content(objectMapper.writeValueAsString(request(id, "full"))))
                .andExpect(status().isOk()).andExpect(content().contentType("application/pdf"))
                .andReturn().getResponse().getContentAsByteArray();
        try (PDDocument document = PDDocument.load(bytes)) {
            String text = new PDFTextStripper().getText(document);
            assertTrue(text.contains("DEPOSIT_REVISED original words"));
            assertTrue(text.contains("OTHER_REVISED <keep>& intact"));
            assertTrue(text.indexOf("DEPOSIT_REVISED") < text.indexOf("OTHER_REVISED"));
            assertTrue(text.contains("剩余条款"));
            assertTrue(text.contains("待确认"));
            assertTrue(text.contains("待填写"));
            assertFalse(text.contains("不得替换修订条款"));
        }
        mockMvc.perform(put("/api/admin/templates/{id}", id).header("Authorization", bearer(admin))
                        .contentType(APPLICATION_JSON).content("{\"status\":0}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.data.templateJson").value(schema));
        mockMvc.perform(post("/api/client/contracts/revised/pdf").header("Authorization", bearer(client))
                        .contentType(APPLICATION_JSON).content(objectMapper.writeValueAsString(request(id, "full"))))
                .andExpect(status().isBadRequest());
    }

    @Test
    void rejectsInvalidCreateUpdateAndExplicitUnavailableSelection() throws Exception {
        String admin = adminLogin();
        for (String json : List.of("{}", schema.replace("{{parties}}", "{{rent}}"), schema.replace("押金,租金", ""))) {
            mockMvc.perform(post("/api/admin/templates").header("Authorization", bearer(admin))
                            .contentType(APPLICATION_JSON).content(objectMapper.writeValueAsString(Map.of("name", "invalid", "templateJson", json))))
                    .andExpect(status().isBadRequest());
        }
        long id = create(admin, schema).path("id").asLong();
        mockMvc.perform(put("/api/admin/templates/{id}", id).header("Authorization", bearer(admin))
                        .contentType(APPLICATION_JSON).content("{\"templateJson\":\"{}\"}"))
                .andExpect(status().isBadRequest());
        String client = registerAndLogin(uniqueUsername());
        for (ContractPdfRequest req : List.of(request(id, "changes"), request(Long.MAX_VALUE, "full"))) {
            mockMvc.perform(post("/api/client/contracts/revised/pdf").header("Authorization", bearer(client))
                            .contentType(APPLICATION_JSON).content(objectMapper.writeValueAsString(req)))
                    .andExpect(status().isBadRequest());
        }
    }
}
