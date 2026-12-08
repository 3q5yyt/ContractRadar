package com.contractradar.dto;

import java.util.List;

public record ContractPdfRequest(
        String contractName,
        String parties,
        String address,
        String signedDate,
        String source,
        List<ContractPdfClause> clauses
) {
}
