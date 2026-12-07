package com.loccoc.admin.service;

import com.loccoc.admin.exception.ForbiddenException;
import com.loccoc.admin.exception.ResourceNotFoundException;
import com.loccoc.admin.exception.ServiceUnavailableException;
import com.loccoc.admin.exception.UnauthorizedException;
import com.loccoc.admin.model.dto.UserAdminQuery;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatusCode;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestClientResponseException;
import org.springframework.web.util.UriBuilder;

import java.time.Instant;
import java.util.List;
import java.util.Locale;

@Component
public class UserDirectoryClient {

    private final RestClient restClient;

    public UserDirectoryClient(
            RestClient.Builder builder,
            @Value("${USER_SERVICE_URL:http://127.0.0.1:8081}") String userServiceUrl) {
        this.restClient = builder.baseUrl(userServiceUrl).build();
    }

    public DirectoryPage listUsers(UserAdminQuery query, String authorization) {
        try {
            DirectoryPage page = restClient.get()
                    .uri(uriBuilder -> buildListUri(uriBuilder, query))
                    .header(HttpHeaders.AUTHORIZATION, authorization)
                    .retrieve()
                    .body(DirectoryPage.class);
            if (page == null || page.data() == null) {
                throw new ServiceUnavailableException("User directory returned an invalid response");
            }
            return page;
        } catch (RestClientResponseException ex) {
            if (ex.getStatusCode().value() == 401) {
                throw new UnauthorizedException("User directory authentication failed");
            }
            if (ex.getStatusCode().value() == 403) {
                throw new ForbiddenException("User directory access is denied");
            }
            if (ex.getStatusCode().value() == 404) {
                throw new ResourceNotFoundException("User directory endpoint was not found");
            }
            throw new ServiceUnavailableException("User directory is unavailable");
        } catch (RestClientException ex) {
            throw new ServiceUnavailableException("User directory is unavailable");
        }
    }

    private java.net.URI buildListUri(UriBuilder uriBuilder, UserAdminQuery query) {
        UriBuilder builder = uriBuilder.path("/users")
                .queryParam("page", query.getPage() + 1)
                .queryParam("limit", query.getSize());
        if (hasText(query.getSearch())) {
            builder.queryParam("search", query.getSearch().trim());
        }
        if (hasText(query.getRole())) {
            builder.queryParam("role", query.getRole().trim().toLowerCase(Locale.ROOT));
        }
        if (hasText(query.getStatus())) {
            builder.queryParam("status", toUserServiceStatus(query.getStatus()));
        }
        if (hasText(query.getTierCode())) {
            builder.queryParam("tierCode", query.getTierCode().trim().toUpperCase(Locale.ROOT));
        }
        return builder.build();
    }

    private String toUserServiceStatus(String displayStatus) {
        return switch (displayStatus.trim().toUpperCase(Locale.ROOT)) {
            case "ACTIVE" -> "active";
            case "BANNED" -> "suspended";
            case "PENDING_VERIFICATION" -> "pending_verification";
            case "INACTIVE" -> "deleted";
            default -> throw new IllegalArgumentException("Unsupported user status");
        };
    }

    private boolean hasText(String value) {
        return value != null && !value.isBlank();
    }

    public record DirectoryPage(List<DirectoryUser> data, long total, int page, int limit) {
    }

    public record DirectoryUser(
            String id,
            String email,
            String username,
            String displayName,
            String phone,
            String avatarUrl,
            String accountStatus,
            String role,
            String currentTierCode,
            String currentTierName,
            Instant createdAt,
            Instant currentTierExpiresAt
    ) {
    }
}
