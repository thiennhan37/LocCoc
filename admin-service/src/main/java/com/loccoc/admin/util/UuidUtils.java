package com.loccoc.admin.util;

import java.util.Locale;
import java.util.UUID;

/**
 * Validates and normalizes UUID identifiers across IAM and Admin boundaries.
 */
public final class UuidUtils {

    private UuidUtils() {
    }

    public static String normalizeUuid(String raw) {
        if (raw == null || raw.isBlank()) {
            throw new IllegalArgumentException("UUID must not be blank");
        }
        return UUID.fromString(raw.trim()).toString().toLowerCase(Locale.ROOT);
    }

    public static String requireUuid(String raw, String fieldName) {
        if (raw == null || raw.isBlank()) {
            throw new IllegalArgumentException(fieldName + " must not be blank");
        }
        try {
            return UUID.fromString(raw.trim()).toString().toLowerCase(Locale.ROOT);
        } catch (IllegalArgumentException ex) {
            throw new IllegalArgumentException(fieldName + " must be a valid UUID");
        }
    }
}
