package com.contractradar;

import com.contractradar.common.BizException;
import com.contractradar.dto.AiAttachment;
import com.contractradar.dto.AiChatMessage;
import com.contractradar.dto.AiChatRequest;
import com.contractradar.service.AiConfigService;
import com.contractradar.service.AiProxyService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.List;
import java.util.concurrent.atomic.AtomicReference;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class AiProxyServiceTest {

    private final ObjectMapper objectMapper = new ObjectMapper();
    private final AiConfigService aiConfigService = mock(AiConfigService.class);
    private final AtomicReference<String> receivedBody = new AtomicReference<>();
    private final AtomicReference<String> receivedFileContentType = new AtomicReference<>();
    private HttpServer server;
    private AiProxyService aiProxyService;

    @BeforeEach
    void setUp() throws Exception {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/v1/files", exchange -> {
            receivedFileContentType.set(exchange.getRequestHeaders().getFirst("Content-Type"));
            exchange.getRequestBody().readAllBytes();
            byte[] response = "{\"id\":\"file-test-1\"}".getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().set("Content-Type", "application/json");
            exchange.sendResponseHeaders(200, response.length);
            exchange.getResponseBody().write(response);
            exchange.close();
        });
        server.createContext("/v1/chat/completions", exchange -> {
            receivedBody.set(new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
            byte[] response = "{\"choices\":[{\"message\":{\"content\":\"ok\"}}]}"
                    .getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().set("Content-Type", "application/json");
            exchange.sendResponseHeaders(200, response.length);
            exchange.getResponseBody().write(response);
            exchange.close();
        });
        server.start();
        String baseUrl = "http://127.0.0.1:" + server.getAddress().getPort() + "/v1";
        when(aiConfigService.resolve()).thenReturn(new AiConfigService.RuntimeConfig(
                baseUrl, baseUrl + "/files", "text-model", "vision-model", "test-key", "test"));
        aiProxyService = new AiProxyService(objectMapper, aiConfigService);
    }

    @AfterEach
    void tearDown() {
        if (server != null) {
            server.stop(0);
        }
    }

    @Test
    void sendsImageAttachmentsInClientOrder() throws Exception {
        AiChatRequest request = new AiChatRequest(
                List.of(new AiChatMessage("user", "识别合同")), null, null, null, null, null,
                List.of(image("page-2.png", "cGFnZTItYnl0ZXM="), image("page-1.png", "cGFnZTEtYnl0ZXM=")));

        Assertions.assertEquals("ok", aiProxyService.chat(request));

        JsonNode root = objectMapper.readTree(receivedBody.get());
        JsonNode content = root.path("messages").path(0).path("content");
        Assertions.assertEquals("vision-model", root.path("model").asText());
        Assertions.assertEquals("data:image/png;base64,cGFnZTItYnl0ZXM=", content.path(1).path("image_url").path("url").asText());
        Assertions.assertEquals("data:image/png;base64,cGFnZTEtYnl0ZXM=", content.path(2).path("image_url").path("url").asText());
    }

    @Test
    void attachmentArrayTakesPriorityAndAttachesToLastUserMessage() throws Exception {
        AiChatRequest request = new AiChatRequest(
                List.of(new AiChatMessage("user", "first request"),
                        new AiChatMessage("assistant", "thinking"),
                        new AiChatMessage("user", "final request")), null, null,
                encoded("legacy"), "legacy.png", "image/png",
                List.of(image("first.png", encoded("first")), image("second.png", encoded("second"))));

        Assertions.assertEquals("ok", aiProxyService.chat(request));

        JsonNode root = objectMapper.readTree(receivedBody.get());
        JsonNode messages = root.path("messages");
        Assertions.assertEquals("first request", messages.path(0).path("content").asText());
        Assertions.assertEquals("thinking", messages.path(1).path("content").asText());
        JsonNode finalContent = messages.path(2).path("content");
        Assertions.assertEquals("final request", finalContent.path(0).path("text").asText());
        Assertions.assertEquals("data:image/png;base64," + encoded("first"),
                finalContent.path(1).path("image_url").path("url").asText());
        Assertions.assertEquals("data:image/png;base64," + encoded("second"),
                finalContent.path(2).path("image_url").path("url").asText());
        Assertions.assertEquals(3, finalContent.size());
        Assertions.assertEquals("vision-model", root.path("model").asText());
    }

    @Test
    void acceptsLegacyRequestJsonWithoutAttachments() throws Exception {
        String legacyJson = "{\"messages\":[{\"role\":\"user\",\"content\":\"hello\"}]}";
        AiChatRequest request = objectMapper.readValue(legacyJson, AiChatRequest.class);

        Assertions.assertEquals("ok", aiProxyService.chat(request));

        JsonNode root = objectMapper.readTree(receivedBody.get());
        Assertions.assertEquals("text-model", root.path("model").asText());
        Assertions.assertTrue(root.path("messages").path(0).path("content").isTextual());
        Assertions.assertEquals("hello", root.path("messages").path(0).path("content").asText());
    }

    @Test
    void preservesLegacySingleImageAttachment() throws Exception {
        AiChatRequest request = new AiChatRequest(
                List.of(new AiChatMessage("user", "识别合同")), null, null,
                "b2xkLWltYWdl", "legacy.jpg", "image/jpeg", null);

        Assertions.assertEquals("ok", aiProxyService.chat(request));

        JsonNode root = objectMapper.readTree(receivedBody.get());
        JsonNode image = root.path("messages").path(0).path("content").path(1);
        Assertions.assertEquals("vision-model", root.path("model").asText());
        Assertions.assertEquals("data:image/jpeg;base64,b2xkLWltYWdl", image.path("image_url").path("url").asText());
    }

    @Test
    void legacyPdfUsesFilesApiAndReferencesUploadedFileInChat() throws Exception {
        AiChatRequest request = new AiChatRequest(
                List.of(new AiChatMessage("user", "summarize")), null, null,
                encoded("%PDF-legacy"), "legacy.pdf", "application/pdf", null);

        Assertions.assertEquals("ok", aiProxyService.chat(request));

        JsonNode root = objectMapper.readTree(receivedBody.get());
        Assertions.assertEquals("vision-model", root.path("model").asText());
        Assertions.assertEquals("file", root.path("messages").path(0).path("content").path(1).path("type").asText());
        Assertions.assertEquals("file-test-1", root.path("messages").path(0).path("content").path(1).path("file_id").asText());
        Assertions.assertTrue(receivedFileContentType.get().startsWith("multipart/form-data;"));
    }

    @Test
    void rejectsInvalidBase64AndTooManyAttachmentsBeforeCallingProvider() {
        AiChatRequest invalidBase64 = new AiChatRequest(
                List.of(new AiChatMessage("user", "识别合同")), null, null, null, null, null,
                List.of(image("bad.png", "%%%")));
        Assertions.assertThrows(BizException.class, () -> aiProxyService.chat(invalidBase64));
        Assertions.assertNull(receivedBody.get());

        List<AiAttachment> tooMany = List.of(
                image("1.png", encoded("1")), image("2.png", encoded("2")),
                image("3.png", encoded("3")), image("4.png", encoded("4")),
                image("5.png", encoded("5")), image("6.png", encoded("6")),
                image("7.png", encoded("7")), image("8.png", encoded("8")),
                image("9.png", encoded("9")));
        AiChatRequest excessive = new AiChatRequest(
                List.of(new AiChatMessage("user", "识别合同")), null, null, null, null, null, tooMany);
        Assertions.assertThrows(BizException.class, () -> aiProxyService.chat(excessive));
        Assertions.assertNull(receivedBody.get());
    }

    @Test
    void rejectsSingleImageLargerThanTenMb() {
        AiChatRequest oversized = new AiChatRequest(
                List.of(new AiChatMessage("user", "识别合同")), null, null, null, null, null,
                List.of(image("large.png", encodedBytes(10 * 1024 * 1024 + 1))));

        Assertions.assertThrows(BizException.class, () -> aiProxyService.chat(oversized));
        Assertions.assertNull(receivedBody.get());
    }

    @Test
    void rejectsMultipleAttachmentsLargerThanTwentyMbInTotal() {
        String largeImage = encodedBytes(7 * 1024 * 1024);
        AiChatRequest oversized = new AiChatRequest(
                List.of(new AiChatMessage("user", "识别合同")), null, null, null, null, null,
                List.of(image("1.png", largeImage), image("2.png", largeImage), image("3.png", largeImage)));

        Assertions.assertThrows(BizException.class, () -> aiProxyService.chat(oversized));
        Assertions.assertNull(receivedBody.get());
    }

    private AiAttachment image(String name, String base64) {
        return new AiAttachment(base64, name, "image/png");
    }

    private String encoded(String value) {
        return Base64.getEncoder().encodeToString(value.getBytes(StandardCharsets.UTF_8));
    }

    private String encodedBytes(int size) {
        return Base64.getEncoder().encodeToString(new byte[size]);
    }
}
