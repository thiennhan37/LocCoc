package com.loccoc.api_gateway.exception;

/** Lỗi nghiệp vụ có mã rõ ràng; {@link GlobalExceptionHandler} sẽ đổi thành phản hồi HTTP. */
public class AppException extends RuntimeException {

  private final ErrorCode errorCode;

  public AppException(ErrorCode errorCode) {
    super(errorCode.getMessage());
    this.errorCode = errorCode;
  }

  public ErrorCode getErrorCode() {
    return errorCode;
  }
}
