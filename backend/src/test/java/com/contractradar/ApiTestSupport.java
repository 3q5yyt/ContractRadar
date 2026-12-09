package com.contractradar;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Assertions;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;

import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * 测试基类：使用内存 H2 和 MockMvc，每个测试方法结束后回滚数据库修改。
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Transactional
public abstract class ApiTestSupport {

    @Autowired
    protected MockMvc mockMvc;

    @Autowired
    protected ObjectMapper objectMapper;

    protected String uniqueUsername() {
        return "t" + (System.nanoTime() % 1_000_000_000L);
    }

    protected String registerAndLogin(String username) throws Exception {
        String response = mockMvc.perform(post("/api/client/auth/register")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "username", username,
                                "password", "123456",
                                "nickname", "测试用户",
                                "phone", ""
                        ))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        JsonNode root = objectMapper.readTree(response);
        Assertions.assertEquals(0, root.path("code").asInt());
        String token = root.path("data").path("token").asText();
        Assertions.assertFalse(token.isBlank());
        return token;
    }

    protected String login(String username, String password) throws Exception {
        String response = mockMvc.perform(post("/api/client/auth/login")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "username", username,
                                "password", password
                        ))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        JsonNode root = objectMapper.readTree(response);
        Assertions.assertEquals(0, root.path("code").asInt());
        return root.path("data").path("token").asText();
    }

    protected String adminLogin() throws Exception {
        String response = mockMvc.perform(post("/api/admin/auth/login")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "username", "admin",
                                "password", "123456"
                        ))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        JsonNode root = objectMapper.readTree(response);
        Assertions.assertEquals(0, root.path("code").asInt());
        return root.path("data").path("token").asText();
    }

    protected String bearer(String token) {
        return "Bearer " + token;
    }
}
