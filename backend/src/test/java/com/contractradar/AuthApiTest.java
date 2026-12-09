package com.contractradar;

import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;

import java.util.Map;

import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class AuthApiTest extends ApiTestSupport {

    @Test
    void seedUserCanLoginAndWrongPasswordIsRejected() throws Exception {
        String token = login("student01", "123456");
        Assertions.assertFalse(token.isBlank());

        mockMvc.perform(post("/api/client/auth/login")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "username", "student01",
                                "password", "wrong-password"
                        ))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value(400))
                .andExpect(jsonPath("$.message").value("用户名或密码错误"));
    }

    @Test
    void protectedClientEndpointsRequireJwt() throws Exception {
        mockMvc.perform(get("/api/client/analyses"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.message").value("请先登录"));

        mockMvc.perform(get("/api/client/analysis-context"))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void registrationValidatesUsernamePhoneAndDuplicate() throws Exception {
        mockMvc.perform(post("/api/client/auth/register")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "username", "ab",
                                "password", "123456",
                                "nickname", "测试",
                                "phone", ""
                        ))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("用户名需为 3-20 位字母、数字或下划线"));

        mockMvc.perform(post("/api/client/auth/register")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "username", uniqueUsername(),
                                "password", "123456",
                                "nickname", "测试",
                                "phone", "123"
                        ))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("请输入 11 位手机号"));

        mockMvc.perform(post("/api/client/auth/register")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "username", "student01",
                                "password", "123456",
                                "nickname", "测试",
                                "phone", ""
                        ))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("用户名已存在"));
    }

    @Test
    void passwordChangeRequiresOldPasswordAndUpdatesLogin() throws Exception {
        String username = uniqueUsername();
        String token = registerAndLogin(username);

        mockMvc.perform(put("/api/client/password")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "oldPassword", "wrong-old",
                                "newPassword", "abcdef"
                        ))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("当前密码错误"));

        mockMvc.perform(put("/api/client/password")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "oldPassword", "123456",
                                "newPassword", "abcdef"
                        ))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value(0));

        mockMvc.perform(post("/api/client/auth/login")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "username", username,
                                "password", "123456"
                        ))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("用户名或密码错误"));

        String newToken = login(username, "abcdef");
        Assertions.assertFalse(newToken.isBlank());

        mockMvc.perform(put("/api/client/password")
                        .header("Authorization", bearer(newToken))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "oldPassword", "abcdef",
                                "newPassword", "abcdef"
                        ))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("新密码不能与当前密码相同"));
    }

    @Test
    void defaultAdminPasswordIs123456() throws Exception {
        mockMvc.perform(post("/api/admin/auth/login")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "username", "admin",
                                "password", "admin123"
                        ))))
                .andExpect(status().isBadRequest());

        Assertions.assertFalse(adminLogin().isBlank());
    }
}
