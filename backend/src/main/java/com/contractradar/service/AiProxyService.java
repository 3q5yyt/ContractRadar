package com.contractradar.service;

import com.contractradar.common.BizException;
import com.contractradar.dto.AiAttachment;
import com.contractradar.dto.AiChatMessage;
import com.contractradar.dto.AiChatRequest;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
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
    private final AiConfigService aiConfigService;

    public AiProxyService(ObjectMapper objectMapper, AiConfigService aiConfigService) {
        this.objectMapper = objectMapper;
        this.aiConfigService = aiConfigService;
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(15000);
        factory.setReadTimeout(180000);
        this.restClient = RestClient.builder().requestFactory(factory).build();
    }

    public String chat(AiChatRequest request) {
        AiConfigService.RuntimeConfig config = aiConfigService.resolve();
        if (!StringUtils.hasText(config.apiKey())) {
            throw new BizException("未配置 DeepSeek API Key，请在管理端“AI 设置”中保存 Key");
        }
        if (request.messages() == null || request.messages().isEmpty()) {
            throw new BizException("AI 消息不能为空");
        }

        List<AiAttachment> attachments = normalizeAttachments(request);
        boolean hasAttachment = !attachments.isEmpty();
        int lastUserIndex = -1;
        for (int i = 0; i < request.messages().size(); i++) {
            if ("user".equals(request.messages().get(i).role())) {
                lastUserIndex = i;
            }
        }
        if (hasAttachment && lastUserIndex < 0) {
            throw new BizException("合同附件需要随用户消息发送");
        }
        boolean orderedAttachments = request.attachments() != null && !request.attachments().isEmpty();
        List<Map<String, Object>> attachmentParts = buildAttachmentParts(attachments, orderedAttachments, config);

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
                parts.addAll(attachmentParts);
                wireMessage.put("content", parts);
            } else {
                wireMessage.put("content", message.content());
            }
            wireMessages.add(wireMessage);
        }

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("model", hasAttachment ? config.visionModel() : config.textModel());
        body.put("messages", wireMessages);
        body.put("temperature", request.temperature() == null ? 0.2 : request.temperature());
        body.put("max_tokens", request.maxTokens() == null ? 4000 : request.maxTokens());
        body.put("stream", false);
        // deepseek-flash 默认开启思考模式，会先消耗 token 输出 reasoning_content；
        // 合同审查需要直接拿 JSON 结果，因此关闭思考模式。
        body.put("thinking", Map.of("type", "disabled"));

        try {
            String response = restClient.post()
                    .uri(chatUrl(config.baseUrl()))
                    .header("Authorization", "Bearer " + config.apiKey())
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

    private List<AiAttachment> normalizeAttachments(AiChatRequest request) {
        if (request.attachments() != null && !request.attachments().isEmpty()) {
            return request.attachments();
        }
        if (StringUtils.hasText(request.attachmentBase64())) {
            return List.of(new AiAttachment(request.attachmentBase64(),
                    request.attachmentName(), request.attachmentMime()));
        }
        return List.of();
    }

    private List<Map<String, Object>> buildAttachmentParts(List<AiAttachment> attachments,
                                                           boolean orderedAttachments,
                                                           AiConfigService.RuntimeConfig config) {
        if (attachments.size() > 8) {
            throw new BizException("一次最多上传 8 个合同附件");
        }
        int totalBytes = 0;
        List<AttachmentPart> prepared = new ArrayList<>();
        for (AiAttachment attachment : attachments) {
            if (attachment == null || !StringUtils.hasText(attachment.base64())) {
                throw new BizException("合同附件内容不能为空");
            }
            String name = StringUtils.hasText(attachment.name()) ? attachment.name() : "contract";
            String mime = StringUtils.hasText(attachment.mime()) ? attachment.mime() : "application/octet-stream";
            boolean image = isImage(mime, name);
            boolean limitedImage = image && orderedAttachments;
            int limit = (limitedImage ? 10 : 25) * 1024 * 1024;
            String sizeError = limitedImage ? "单张合同图片不能超过 10 MB" : "单个合同附件不能超过 25 MB";
            if (attachment.base64().length() > ((limit + 2) / 3) * 4) {
                throw new BizException(sizeError);
            }
            byte[] decoded;
            try {
                decoded = Base64.getDecoder().decode(attachment.base64());
            } catch (IllegalArgumentException e) {
                throw new BizException("合同文件编码不正确");
            }
            if (decoded.length > limit) {
                throw new BizException(sizeError);
            }
            totalBytes += decoded.length;
            if (attachments.size() > 1 && totalBytes > 20 * 1024 * 1024) {
                throw new BizException("多个合同附件合计不能超过 20 MB");
            }
            prepared.add(new AttachmentPart(name, mime, image ? attachment.base64() : null,
                    image ? null : decoded));
        }

        List<Map<String, Object>> parts = new ArrayList<>();
        for (AttachmentPart part : prepared) {
            if (part.base64() != null) {
                parts.add(Map.of("type", "image_url", "image_url",
                        Map.of("url", "data:" + part.mime() + ";base64," + part.base64())));
            } else {
                parts.add(Map.of("type", "file", "file_id", uploadFile(part.bytes(), part.name(), config)));
            }
        }
        return parts;
    }

    private record AttachmentPart(String name, String mime, String base64, byte[] bytes) {
    }

    private String uploadFile(byte[] bytes, String fileName, AiConfigService.RuntimeConfig config) {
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
                    .uri(config.filesUrl())
                    .header("Authorization", "Bearer " + config.apiKey())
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

    private String chatUrl(String baseUrl) {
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
