package com.loccoc.post_service.service;

import org.springframework.http.MediaType;

/** Nội dung một file media kèm kiểu dữ liệu thật của nó, để controller khai báo đúng Content-Type. */
public record MediaPayload(byte[] bytes, MediaType contentType) {}
