package com.contractradar.controller;

import com.contractradar.dto.ContractPdfRequest;
import com.contractradar.service.ContractPdfService;
import jakarta.validation.Valid;
import org.springframework.http.CacheControl;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/client/contracts")
public class ContractPdfController {

    private final ContractPdfService contractPdfService;

    public ContractPdfController(ContractPdfService contractPdfService) {
        this.contractPdfService = contractPdfService;
    }

    @PostMapping(value = "/revised/pdf", produces = MediaType.APPLICATION_PDF_VALUE)
    public ResponseEntity<byte[]> pdf(@Valid @RequestBody ContractPdfRequest request) {
        byte[] pdf = contractPdfService.generate(request);
        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.APPLICATION_PDF);
        headers.setContentDisposition(ContentDisposition.attachment()
                .filename("revised-rental-contract.pdf")
                .build());
        headers.setCacheControl(CacheControl.noStore());
        return ResponseEntity.ok().headers(headers).body(pdf);
    }
}
