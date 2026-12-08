package com.contractradar.service;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.contractradar.dto.AiConfigRequest;
import com.contractradar.dto.AiConfigView;
import com.contractradar.entity.SystemConfig;
import com.contractradar.mapper.SystemConfigMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;

import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.Base64;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

@Service
public class AiConfigService {

    private static final Logger log = LoggerFactory.getLogger(AiConfigService.class);
    private static final String KEY_BASE_URL = "ai.base-url";
    private static final String KEY_FILES_URL = "ai.files-url";
    private static final String KEY_MODEL = "ai.model";
    private static final String KEY_VISION_MODEL = "ai.vision-model";
    private static final String KEY_API_KEY = "ai.api-key";
    private static final String KEY_SOURCE_DATABASE = "database";
    private static final String KEY_SOURCE_ENVIRONMENT = "environment";
    private static final String KEY_SOURCE_NONE = "none";

    private final SystemConfigMapper configMapper;
    private final SecretKeySpec secretKey;

    @Value("${ai.base-url:https://api.deepseek.com/v1}")
    private String defaultBaseUrl;

    @Value("${ai.files-url:https://api.deepseek.com/files}")
    private String defaultFilesUrl;

    @Value("${ai.model:deepseek-chat}")
    private String defaultModel;

    @Value("${ai.vision-model:deepseek-flash}")
    private String defaultVisionModel;

    @Value("${ai.api-key:}")
    private String environmentApiKey;

    public AiConfigService(SystemConfigMapper configMapper,
                           @Value("${app.config-secret:}") String configSecret,
                           @Value("${jwt.secret}") String jwtSecret) {
        this.configMapper = configMapper;
        String secret = StringUtils.hasText(configSecret) ? configSecret : jwtSecret;
        try {
            byte[] hash = MessageDigest.getInstance("SHA-256").digest(secret.getBytes(StandardCharsets.UTF_8));
            this.secretKey = new SecretKeySpec(hash, "AES");
        } catch (Exception e) {
            throw new IllegalStateException("初始化配置加密密钥失败", e);
        }
    }

    public RuntimeConfig resolve() {
        Map<String, SystemConfig> configs = loadConfigs();
        String baseUrl = value(configs, KEY_BASE_URL, defaultBaseUrl);
        String filesUrl = value(configs, KEY_FILES_URL, defaultFilesUrl);
        String model = value(configs, KEY_MODEL, defaultModel);
        String visionModel = value(configs, KEY_VISION_MODEL, defaultVisionModel);

        String databaseKey = decrypt(value(configs, KEY_API_KEY, ""));
        String apiKey = databaseKey;
        String keySource = StringUtils.hasText(apiKey) ? KEY_SOURCE_DATABASE : KEY_SOURCE_NONE;
        if (!StringUtils.hasText(apiKey) && StringUtils.hasText(environmentApiKey)) {
            apiKey = environmentApiKey;
            keySource = KEY_SOURCE_ENVIRONMENT;
        }
        return new RuntimeConfig(baseUrl, filesUrl, model, visionModel, apiKey, keySource);
    }

    public AiConfigView view() {
        RuntimeConfig runtime = resolve();
        Map<String, SystemConfig> configs = loadConfigs();
        SystemConfig apiConfig = configs.get(KEY_API_KEY);
        return new AiConfigView(
                runtime.baseUrl(),
                runtime.filesUrl(),
                runtime.textModel(),
                runtime.visionModel(),
                mask(runtime.apiKey()),
                StringUtils.hasText(runtime.apiKey()),
                runtime.keySource(),
                apiConfig == null ? null : apiConfig.getUpdatedAt()
        );
    }

    public AiConfigView update(AiConfigRequest request) {
        put(KEY_BASE_URL, request.baseUrl().trim());
        put(KEY_FILES_URL, request.filesUrl().trim());
        put(KEY_MODEL, request.model().trim());
        put(KEY_VISION_MODEL, request.visionModel().trim());
        if (StringUtils.hasText(request.apiKey())) {
            put(KEY_API_KEY, encrypt(request.apiKey().trim()));
        }
        return view();
    }

    private Map<String, SystemConfig> loadConfigs() {
        List<SystemConfig> rows = configMapper.selectList(Wrappers.<SystemConfig>lambdaQuery());
        Map<String, SystemConfig> result = new HashMap<>();
        for (SystemConfig row : rows) {
            result.put(row.getConfigKey(), row);
        }
        return result;
    }

    private String value(Map<String, SystemConfig> configs, String key, String fallback) {
        SystemConfig config = configs.get(key);
        if (config == null || !StringUtils.hasText(config.getConfigValue())) {
            return fallback;
        }
        return config.getConfigValue();
    }

    private void put(String key, String value) {
        SystemConfig existing = configMapper.selectById(key);
        if (existing == null) {
            SystemConfig config = new SystemConfig();
            config.setConfigKey(key);
            config.setConfigValue(value);
            config.setUpdatedAt(LocalDateTime.now());
            configMapper.insert(config);
        } else {
            existing.setConfigValue(value);
            existing.setUpdatedAt(LocalDateTime.now());
            configMapper.updateById(existing);
        }
    }

    private String mask(String apiKey) {
        if (!StringUtils.hasText(apiKey)) {
            return "";
        }
        if (apiKey.length() <= 8) {
            return "****";
        }
        return apiKey.substring(0, 3) + "****" + apiKey.substring(apiKey.length() - 4);
    }

    private String encrypt(String plainText) {
        try {
            byte[] iv = new byte[12];
            new SecureRandom().nextBytes(iv);
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.ENCRYPT_MODE, secretKey, new GCMParameterSpec(128, iv));
            byte[] encrypted = cipher.doFinal(plainText.getBytes(StandardCharsets.UTF_8));
            byte[] output = new byte[iv.length + encrypted.length];
            System.arraycopy(iv, 0, output, 0, iv.length);
            System.arraycopy(encrypted, 0, output, iv.length, encrypted.length);
            return Base64.getEncoder().encodeToString(output);
        } catch (Exception e) {
            throw new IllegalStateException("加密 API Key 失败", e);
        }
    }

    private String decrypt(String cipherText) {
        if (!StringUtils.hasText(cipherText)) {
            return "";
        }
        try {
            byte[] input = Base64.getDecoder().decode(cipherText);
            if (input.length <= 12) {
                return "";
            }
            byte[] iv = new byte[12];
            byte[] encrypted = new byte[input.length - 12];
            System.arraycopy(input, 0, iv, 0, 12);
            System.arraycopy(input, 12, encrypted, 0, encrypted.length);
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.DECRYPT_MODE, secretKey, new GCMParameterSpec(128, iv));
            return new String(cipher.doFinal(encrypted), StandardCharsets.UTF_8);
        } catch (Exception e) {
            log.warn("AI API Key 解密失败，请重新在管理端保存 Key");
            return "";
        }
    }

    public record RuntimeConfig(
            String baseUrl,
            String filesUrl,
            String textModel,
            String visionModel,
            String apiKey,
            String keySource
    ) {
    }
}
