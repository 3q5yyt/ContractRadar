package com.contractradar;

import com.contractradar.entity.AppUser;
import com.contractradar.mapper.AnalysisRecordMapper;
import com.contractradar.mapper.AppUserMapper;
import com.contractradar.mapper.FeedbackMapper;
import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import java.util.LinkedHashMap;
import java.util.Map;

import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class AuthApiTest extends ApiTestSupport {

    @Autowired
    private AppUserMapper appUserMapper;

    @Autowired
    private AnalysisRecordMapper analysisRecordMapper;

    @Autowired
    private FeedbackMapper feedbackMapper;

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
    void profileAvatarAndAccountDeletionCascade() throws Exception {
        String username = uniqueUsername();
        String token = registerAndLogin(username);

        mockMvc.perform(put("/api/client/profile")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "nickname", "头像测试",
                                "phone", "",
                                "avatar", "gold"
                        ))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.avatar").value("gold"));

        mockMvc.perform(get("/api/client/auth/me")
                        .header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.avatar").value("gold"));

        AppUser user = appUserMapper.selectOne(
                Wrappers.<AppUser>lambdaQuery().eq(AppUser::getUsername, username));
        Assertions.assertNotNull(user);

        Map<String, Object> analysis = new LinkedHashMap<>();
        analysis.put("contractName", "注销测试合同");
        analysis.put("overallScore", 80);
        analysis.put("highCount", 0);
        analysis.put("mediumCount", 0);
        analysis.put("lowCount", 0);
        analysis.put("summary", "注销测试");
        analysis.put("source", "api");
        analysis.put("resultJson", "{\"risks\":[]}");
        analysis.put("contractJson", "{\"clauses\":[]}");
        analysis.put("acceptedRiskIds", "[]");
        analysis.put("revisedContractJson", "");
        mockMvc.perform(post("/api/client/analyses")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(analysis)))
                .andExpect(status().isOk());

        mockMvc.perform(post("/api/client/feedback")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "content", "注销测试反馈"
                        ))))
                .andExpect(status().isOk());

        Assertions.assertEquals(1, analysisRecordMapper.selectCount(
                Wrappers.<com.contractradar.entity.AnalysisRecord>lambdaQuery()
                        .eq(com.contractradar.entity.AnalysisRecord::getUserId, user.getId())));
        Assertions.assertEquals(1, feedbackMapper.selectCount(
                Wrappers.<com.contractradar.entity.Feedback>lambdaQuery()
                        .eq(com.contractradar.entity.Feedback::getUserId, user.getId())));

        mockMvc.perform(post("/api/client/account/delete")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "password", "wrong-password"
                        ))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("密码错误，无法注销账号"));

        mockMvc.perform(post("/api/client/account/delete")
                        .header("Authorization", bearer(token))
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "password", "123456"
                        ))))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value(0));

        Assertions.assertNull(appUserMapper.selectOne(
                Wrappers.<AppUser>lambdaQuery().eq(AppUser::getUsername, username)));
        Assertions.assertEquals(0, analysisRecordMapper.selectCount(
                Wrappers.<com.contractradar.entity.AnalysisRecord>lambdaQuery()
                        .eq(com.contractradar.entity.AnalysisRecord::getUserId, user.getId())));
        Assertions.assertEquals(0, feedbackMapper.selectCount(
                Wrappers.<com.contractradar.entity.Feedback>lambdaQuery()
                        .eq(com.contractradar.entity.Feedback::getUserId, user.getId())));

        mockMvc.perform(post("/api/client/auth/login")
                        .contentType(APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of(
                                "username", username,
                                "password", "123456"
                        ))))
                .andExpect(status().isBadRequest());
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
