package com.contractradar;

import com.contractradar.entity.AnalysisRecord;
import com.contractradar.mapper.AnalysisRecordMapper;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.Map;

import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class HistoryApiTest extends ApiTestSupport {

    @Autowired
    private AnalysisRecordMapper analysisRecordMapper;

    private Map<String, Object> analysisPayload(String contractName) {
        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("contractName", contractName);
        payload.put("overallScore", 80);
        payload.put("highCount", 0);
        payload.put("mediumCount", 1);
        payload.put("lowCount", 0);
        payload.put("summary", "自动化测试合同");
        payload.put("source", "api");
        payload.put("resultJson", "{\"contractId\":\"c1\",\"risks\":[]}");
        payload.put("contractJson",
                "{\"id\":\"c1\",\"name\":\"" + contractName + "\",\"parties\":\"\",\"address\":\"\",\"signedDate\":\"\",\"clauses\":[]}");
        payload.put("acceptedRiskIds", "[]");
        payload.put("revisedContractJson", "");
        return payload;
    }

    private long saveAnalysis(String token, String contractName) throws Exception {
        String response = mockMvc.perform(post("/api/client/analyses")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(analysisPayload(contractName))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value(0))
                .andExpect(jsonPath("$.data.contractJson").isNotEmpty())
                .andReturn().getResponse().getContentAsString();
        return objectMapper.readTree(response).path("data").path("id").asLong();
    }

    @Test
    void historyCanBeSavedUpdatedFetchedAndCleared() throws Exception {
        String token = registerAndLogin(uniqueUsername());
        long id = saveAnalysis(token, "自动化历史合同");

        String listResponse = mockMvc.perform(get("/api/client/analyses")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data[0].contractName").value("自动化历史合同"))
                .andExpect(jsonPath("$.data[0].acceptedRiskIds").value("[]"))
                .andReturn().getResponse().getContentAsString();
        JsonNode list = objectMapper.readTree(listResponse).path("data");
        Assertions.assertEquals(1, list.size());
        Assertions.assertTrue(list.get(0).path("contractJson").asText().contains("自动化历史合同"));

        mockMvc.perform(put("/api/client/analyses/" + id + "/progress")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "acceptedRiskIds", "[\"r1\"]",
                                "revisedContractJson", "{\"id\":\"revised\",\"clauses\":[]}"
                        ))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.acceptedRiskIds").value("[\"r1\"]"))
                .andExpect(jsonPath("$.data.revisedContractJson").value("{\"id\":\"revised\",\"clauses\":[]}"));

        mockMvc.perform(get("/api/client/analyses/" + id)
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.acceptedRiskIds").value("[\"r1\"]"))
                .andExpect(jsonPath("$.data.revisedContractJson").isNotEmpty());

        mockMvc.perform(delete("/api/client/analyses")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk());

        mockMvc.perform(get("/api/client/analyses")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data").isEmpty());
    }

    @Test
    void historyIsIsolatedBetweenUsers() throws Exception {
        String tokenA = registerAndLogin(uniqueUsername());
        String tokenB = registerAndLogin(uniqueUsername());
        long idA = saveAnalysis(tokenA, "用户A的合同");

        mockMvc.perform(get("/api/client/analyses/" + idA)
                        .header("Authorization", bearer(tokenB)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("分析记录不存在"));

        String listB = mockMvc.perform(get("/api/client/analyses")
                        .header("Authorization", bearer(tokenB)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        Assertions.assertTrue(objectMapper.readTree(listB).path("data").isEmpty());
    }

    @Test
    void feedbackIsStoredAndVisibleToAdmin() throws Exception {
        String userToken = registerAndLogin(uniqueUsername());
        long analysisId = saveAnalysis(userToken, "反馈关联合同");
        String feedbackContent = "[自动化测试] 反馈链路验证";

        mockMvc.perform(post("/api/client/feedback")
                        .header("Authorization", bearer(userToken))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "analysisId", analysisId,
                                "content", feedbackContent
                        ))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.analysisId").value(analysisId))
                .andExpect(jsonPath("$.data.content").value(feedbackContent));

        String adminToken = adminLogin();
        String response = mockMvc.perform(get("/api/admin/feedback")
                        .header("Authorization", bearer(adminToken)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        JsonNode feedbacks = objectMapper.readTree(response).path("data");
        boolean found = false;
        for (JsonNode feedback : feedbacks) {
            if (feedbackContent.equals(feedback.path("content").asText())) {
                found = true;
                Assertions.assertEquals(analysisId, feedback.path("analysisId").asLong());
                break;
            }
        }
        Assertions.assertTrue(found);
    }

    @Test
    void historyPageSupportsSearchAndPagination() throws Exception {
        String token = registerAndLogin(uniqueUsername());
        saveAnalysis(token, "分页合同A");
        saveAnalysis(token, "分页合同B");
        saveAnalysis(token, "分页合同C");

        String firstPage = mockMvc.perform(get("/api/client/analyses/page")
                        .param("page", "0")
                        .param("size", "2")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.total").value(3))
                .andExpect(jsonPath("$.data.hasMore").value(true))
                .andReturn().getResponse().getContentAsString();
        Assertions.assertEquals(2, objectMapper.readTree(firstPage).path("data").path("records").size());

        String secondPage = mockMvc.perform(get("/api/client/analyses/page")
                        .param("page", "1")
                        .param("size", "2")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.total").value(3))
                .andExpect(jsonPath("$.data.hasMore").value(false))
                .andReturn().getResponse().getContentAsString();
        Assertions.assertEquals(1, objectMapper.readTree(secondPage).path("data").path("records").size());

        mockMvc.perform(get("/api/client/analyses/page")
                        .param("keyword", "分页合同B")
                        .param("page", "0")
                        .param("size", "10")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.total").value(1))
                .andExpect(jsonPath("$.data.records[0].contractName").value("分页合同B"));
    }

    @Test
    void historyPageSupportsDateFilterAndSingleDelete() throws Exception {
        String token = registerAndLogin(uniqueUsername());
        long oldId = saveAnalysis(token, "旧合同");
        AnalysisRecord oldRecord = analysisRecordMapper.selectById(oldId);
        oldRecord.setCreatedAt(LocalDateTime.now().minusDays(40));
        analysisRecordMapper.updateById(oldRecord);

        mockMvc.perform(get("/api/client/analyses/page")
                        .param("days", "7")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.total").value(0));

        mockMvc.perform(get("/api/client/analyses/page")
                        .param("days", "60")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.total").value(1));

        String otherToken = registerAndLogin(uniqueUsername());
        mockMvc.perform(delete("/api/client/analyses/" + oldId)
                        .header("Authorization", bearer(otherToken)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("分析记录不存在"));

        mockMvc.perform(delete("/api/client/analyses/" + oldId)
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk());

        mockMvc.perform(get("/api/client/analyses/page")
                        .param("days", "60")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.total").value(0));
    }

    @Test
    void analysisContextContainsManagedTemplatesRulesAndLaws() throws Exception {
        String token = registerAndLogin(uniqueUsername());
        mockMvc.perform(get("/api/client/analysis-context")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.templates").isNotEmpty())
                .andExpect(jsonPath("$.data.riskRules").isNotEmpty())
                .andExpect(jsonPath("$.data.laws").isNotEmpty())
                .andExpect(jsonPath("$.data.disabledRiskTypes").isEmpty());
    }
}
