package com.contractradar;

import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;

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
