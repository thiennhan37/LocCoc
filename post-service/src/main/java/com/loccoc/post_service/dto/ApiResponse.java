package com.loccoc.post_service.dto;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.loccoc.post_service.exception.ErrorCode;

/**
 * Khuôn phản hồi chung {@code {code, message, result}} của hệ thống.
 *
 * <p>{@code ALWAYS} giữ lại trường {@code result: null} khi có lỗi, để client luôn nhận đủ 3 trường.
 */
@JsonInclude(JsonInclude.Include.ALWAYS)
public record ApiResponse<T>(int code, String message, T result) {

  private static final int SUCCESS_CODE = 1000;

  public static <T> ApiResponse<T> success(T result) {
    return new ApiResponse<>(SUCCESS_CODE, "Successful", result);
  }

  public static ApiResponse<Void> error(ErrorCode errorCode) {
    return new ApiResponse<>(errorCode.getCode(), errorCode.getMessage(), null);
  }
}
