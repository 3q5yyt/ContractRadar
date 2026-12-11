package com.contractradar.dto;

import java.util.List;

public record ContractPdfRequest(
        String contractName,
        String parties,
        String address,
        String signedDate,
        String source,
        List<ContractPdfClause> clauses,
        Long templateId
) {
    public ContractPdfRequest(String contractName, String parties, String address, String signedDate,
                              String source, List<ContractPdfClause> clauses) {
        this(contractName, parties, address, signedDate, source, clauses, null);
    }
}
