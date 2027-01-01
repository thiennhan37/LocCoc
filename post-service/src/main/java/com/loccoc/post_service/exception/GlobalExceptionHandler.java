package com.loccoc.post_service.exception;

import com.loccoc.post_service.dto.ApiResponse;
import jakarta.servlet.http.HttpServletRequest;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.TypeMismatchException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.ErrorResponse;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

/** Đổi mọi exception thành {@link ApiResponse}, không bao giờ để lộ chi tiết nội bộ ra client. */
@RestControllerAdvice
public class GlobalExceptionHandler {

  private static final Logger LOG = LoggerFactory.getLogger(GlobalExceptionHandler.class);

  /** Lỗi do chính code của ta chủ động ném ra. */
  @ExceptionHandler(AppException.class)
  public ResponseEntity<ApiResponse<Void>> handleAppException(
      AppException exception, HttpServletRequest request) {
    ErrorCode code = exception.getErrorCode();
    logServerError(exception, code.getStatusCode().value(), request);
    return ResponseEntity.status(code.getStatusCode()).body(ApiResponse.error(code));
  }

  /** Dữ liệu vi phạm ràng buộc {@code @Valid}. */
  @ExceptionHandler(MethodArgumentNotValidException.class)
  public ResponseEntity<ApiResponse<Void>> handleValidation(
      MethodArgumentNotValidException exception) {
    return ResponseEntity.badRequest().body(ApiResponse.error(ErrorCode.VALIDATION_FAILED));
  }

  /** JSON hỏng hoặc tham số sai kiểu. */
  @ExceptionHandler({HttpMessageNotReadableException.class, TypeMismatchException.class})
  public ResponseEntity<ApiResponse<Void>> handleInvalidInput(Exception exception) {
    return ResponseEntity.badRequest().body(ApiResponse.error(ErrorCode.INVALID_PARAMETER));
  }

  /** Các lỗi còn lại: lỗi của Spring thì giữ nguyên status và header, lỗi lạ thì trả 500. */
  @ExceptionHandler(Exception.class)
  public ResponseEntity<ApiResponse<Void>> handleException(
      Exception exception, HttpServletRequest request) {
    if (exception instanceof ErrorResponse springError) {
      int status = springError.getStatusCode().value();
      logServerError(exception, status, request);
      return ResponseEntity.status(status)
          .headers(springError.getHeaders())
          .body(ApiResponse.error(ErrorCode.fromHttpStatus(status)));
    }
    logServerError(exception, HttpStatus.INTERNAL_SERVER_ERROR.value(), request);
    return ResponseEntity.internalServerError()
        .body(ApiResponse.error(ErrorCode.UNCATEGORIZED_EXCEPTION));
  }

  /** Chỉ ghi log lỗi 5xx, và chỉ ghi tên class vì message có thể chứa dữ liệu nhạy cảm. */
  private void logServerError(Exception exception, int status, HttpServletRequest request) {
    if (status >= 500) {
      LOG.error(
          "Post service error status={} requestId={} type={}",
          status,
          request.getAttribute("requestId"),
          exception.getClass().getSimpleName());
    }
  }
}
