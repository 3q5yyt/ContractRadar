package com.contractradar.dto;

import java.util.List;

public record LawAiSearchResponse(String query, List<LawAiCandidate> candidates) {
}
