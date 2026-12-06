package com.contractradar.dto;

import com.contractradar.entity.AppUser;

public record ClientLoginResponse(String token, AppUser user) {
}
