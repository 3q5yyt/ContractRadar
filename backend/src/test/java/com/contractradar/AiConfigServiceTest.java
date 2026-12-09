package com.contractradar;

import com.contractradar.dto.AiConfigRequest;
import com.contractradar.dto.AiConfigView;
import com.contractradar.entity.SystemConfig;
import com.contractradar.mapper.SystemConfigMapper;
import com.contractradar.service.AiConfigService;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

class AiConfigServiceTest extends ApiTestSupport {

    @Autowired
    private AiConfigService aiConfigService;

    @Autowired
    private SystemConfigMapper systemConfigMapper;

    @Test
    void apiKeyIsEncryptedStoredMaskedAndResolved() {
        String apiKey = "sk-test-only-123456";
        AiConfigView view = aiConfigService.update(new AiConfigRequest(
                "https://api.deepseek.com/v1",
                "https://api.deepseek.com/files",
                "deepseek-chat",
                "deepseek-flash",
                apiKey
        ));

        Assertions.assertTrue(view.hasApiKey());
        Assertions.assertEquals("database", view.keySource());
        Assertions.assertTrue(view.apiKeyMasked().contains("****"));
        Assertions.assertFalse(view.apiKeyMasked().contains(apiKey));

        SystemConfig stored = systemConfigMapper.selectById("ai.api-key");
        Assertions.assertNotNull(stored);
        Assertions.assertNotEquals(apiKey, stored.getConfigValue());
        Assertions.assertFalse(stored.getConfigValue().contains(apiKey));

        AiConfigService.RuntimeConfig runtime = aiConfigService.resolve();
        Assertions.assertEquals(apiKey, runtime.apiKey());
        Assertions.assertEquals("database", runtime.keySource());

        aiConfigService.update(new AiConfigRequest(
                "https://api.deepseek.com/v1",
                "https://api.deepseek.com/files",
                "deepseek-chat",
                "deepseek-flash",
                ""
        ));
        Assertions.assertEquals(apiKey, aiConfigService.resolve().apiKey());
    }
}
