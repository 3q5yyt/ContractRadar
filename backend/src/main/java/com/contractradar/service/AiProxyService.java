package com.contractradar.service;

import com.contractradar.common.BizException;
import com.contractradar.dto.AiChatMessage;
import com.contractradar.dto.AiChatRequest;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Service;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.util.StringUtils;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;

import java.util.ArrayList;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

@Service
public class AiProxyService {

    private final ObjectMapper objectMapper;
    private final RestClient restClient;

    @Value("${ai.base-url:https://api.deepseek.com/v1}")
    private String baseUrl;

    @Value("${ai.files-url:https://api.deepseek.com/files}")
    private String filesUrl;

    @Value("${ai.api-key:}")
    private String apiKey;

    @Value("${ai.model:deepseek-chat}")
    private String textModel;

    @Value("${ai.vision-model:deepseek-flash}")
    private String visionModel;

    public AiProxyService(ObjectMapper objectMapper) {
        this.objectMapper = objectMapper;
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(15000);
        factory.setReadTimeout(180000);
        this.restClient = RestClient.builder().requestFactory(factory).build();
    }

    public String chat(AiChatRequest request) {
        if (!StringUtils.hasText(apiKey)) {
            throw new BizException("后端未配置 DeepSeek API Key，请设置 DEEPSEEK_API_KEY");
        }
        if (request.messages() == null || request.messages().isEmpty()) {
            throw new BizException("AI 消息不能为空");
        }

        String attachmentBase64 = request.attachmentBase64();
        boolean hasAttachment = StringUtils.hasText(attachmentBase64);
        String attachmentName = StringUtils.hasText(request.attachmentName())
                ? request.attachmentName() : "contract";
        String attachmentMime = StringUtils.hasText(request.attachmentMime())
                ? request.attachmentMime() : "application/octet-stream";

        String fileId = null;
        boolean imageAttachment = hasAttachment && isImage(attachmentMime, attachmentName);
        if (hasAttachment && !imageAttachment) {
            fileId = uploadFile(attachmentBase64, attachmentName);
        }

        int lastUserIndex = -1;
        for (int i = 0; i < request.messages().size(); i++) {
            if ("user".equals(request.messages().get(i).role())) {
                lastUserIndex = i;
            }
        }

        List<Map<String, Object>> wireMessages = new ArrayList<>();
        for (int i = 0; i < request.messages().size(); i++) {
            AiChatMessage message = request.messages().get(i);
            Map<String, Object> wireMessage = new LinkedHashMap<>();
            wireMessage.put("role", message.role());
            if (hasAttachment && i == lastUserIndex) {
                List<Map<String, Object>> parts = new ArrayList<>();
                Map<String, Object> textPart = new LinkedHashMap<>();
                textPart.put("type", "text");
                textPart.put("text", message.content());
                parts.add(textPart);

                if (imageAttachment) {
                    Map<String, Object> imageUrl = new LinkedHashMap<>();
                    imageUrl.put("url", "data:" + attachmentMime + ";base64," + attachmentBase64);
                    Map<String, Object> imagePart = new LinkedHashMap<>();
                    imagePart.put("type", "image_url");
                    imagePart.put("image_url", imageUrl);
                    parts.add(imagePart);
                } else {
                    Map<String, Object> filePart = new LinkedHashMap<>();
                    filePart.put("type", "file");
                    filePart.put("file_id", fileId);
                    parts.add(filePart);
                }
                wireMessage.put("content", parts);
            } else {
                wireMessage.put("content", message.content());
            }
            wireMessages.add(wireMessage);
        }

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("model", hasAttachment ? visionModel : textModel);
        body.put("messages", wireMessages);
        body.put("temperature", request.temperature() == null ? 0.2 : request.temperature());
        body.put("max_tokens", request.maxTokens() == null ? 4000 : request.maxTokens());
        body.put("stream", false);
        // deepseek-flash 默认开启思考模式，会先消耗 token 输出 reasoning_content；
        // 合同审查需要直接拿 JSON 结果，因此关闭思考模式。
        body.put("thinking", Map.of("type", "disabled"));

        try {
            String response = restClient.post()
                    .uri(chatUrl())
                    .header("Authorization", "Bearer " + apiKey)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(body)
                    .retrieve()
                    .body(String.class);
            JsonNode root = objectMapper.readTree(response == null ? "{}" : response);
            JsonNode contentNode = root.path("choices").path(0).path("message").path("content");
            if (contentNode.isMissingNode() || contentNode.isNull()) {
                throw new BizException("DeepSeek 返回内容为空");
            }
            if (contentNode.isArray()) {
                StringBuilder builder = new StringBuilder();
                for (JsonNode part : contentNode) {
                    if ("text".equals(part.path("type").asText())) {
                        builder.append(part.path("text").asText());
                    }
                }
                return builder.toString();
            }
            String content = contentNode.asText();
            if (!StringUtils.hasText(content)) {
                throw new BizException("DeepSeek 返回内容为空");
            }
            return content;
        } catch (BizException e) {
            throw e;
        } catch (RestClientResponseException e) {
            throw new BizException("DeepSeek 请求失败：" + truncate(e.getResponseBodyAsString()));
        } catch (Exception e) {
            throw new BizException("AI 服务调用失败：" + e.getMessage());
        }
    }

    private String uploadFile(String base64, String fileName) {
        byte[] bytes;
        try {
            bytes = Base64.getDecoder().decode(base64);
        } catch (IllegalArgumentException e) {
            throw new BizException("合同文件编码不正确");
        }
        ByteArrayResource resource = new ByteArrayResource(bytes) {
            @Override
            public String getFilename() {
                return fileName;
            }
        };
        MultiValueMap<String, Object> form = new LinkedMultiValueMap<>();
        form.add("purpose", "text_recognition");
        form.add("file", resource);

        try {
            String response = restClient.post()
                    .uri(filesUrl)
                    .header("Authorization", "Bearer " + apiKey)
                    .contentType(MediaType.MULTIPART_FORM_DATA)
                    .body(form)
                    .retrieve()
                    .body(String.class);
            JsonNode root = objectMapper.readTree(response == null ? "{}" : response);
            String id = root.path("id").asText();
            if (!StringUtils.hasText(id)) {
                throw new BizException("DeepSeek 文件解析未返回 file_id");
            }
            return id;
        } catch (BizException e) {
            throw e;
        } catch (RestClientResponseException e) {
            throw new BizException("合同文件解析失败：" + truncate(e.getResponseBodyAsString()));
        } catch (Exception e) {
            throw new BizException("合同文件上传失败：" + e.getMessage());
        }
    }

    private boolean isImage(String mime, String fileName) {
        if (StringUtils.hasText(mime) && mime.toLowerCase().startsWith("image/")) {
            return true;
        }
        String lower = fileName.toLowerCase();
        return lower.endsWith(".jpg") || lower.endsWith(".jpeg") || lower.endsWith(".png")
                || lower.endsWith(".webp") || lower.endsWith(".gif") || lower.endsWith(".bmp");
    }

    private String chatUrl() {
        String url = baseUrl.trim();
        while (url.endsWith("/")) {
            url = url.substring(0, url.length() - 1);
        }
        if (!url.endsWith("/chat/completions")) {
            url = url + "/chat/completions";
        }
        return url;
    }

    private String truncate(String text) {
        if (text == null) {
            return "";
        }
        return text.length() > 500 ? text.substring(0, 500) : text;
    }
}
