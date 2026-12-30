# ADR-028 · Xếp hạng lại ảnh theo đối tượng

Ngày 15/12/2026. Dùng tín hiệu đối tượng trong Post sau khi áp dụng bộ lọc, xác minh phiên bản và hợp nhất các nguồn. Giữ nguyên hợp đồng tìm ảnh, câu gửi AI và dữ liệu lưu trữ. Đọc một lần các nhãn v1 hiện hành của tối đa 50 ứng viên đầu. Ưu tiên mềm ảnh xác nhận đủ đối tượng, giữ ứng viên thiếu nhãn và bỏ qua phép tăng hạng cho phủ định hoặc lựa chọn. Dùng thêm nội dung caption và thẻ khi có. Tắt bằng SEARCH_OBJECT_RERANK_ENABLED=false.

Điểm hạng gộp là điểm tương đối. Bước này không quyết định có trả rỗng hay không. Dùng cùng tín hiệu Gemini và cùng album COCO val2017 để so sánh khi tắt và bật. [Đặc tả](../specs/moments/object-reranking.md)
