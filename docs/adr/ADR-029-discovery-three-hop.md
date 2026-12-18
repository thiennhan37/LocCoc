# ADR-029 — Giảm số lần mở rộng đường ba bước

16/12/2026 · Đã triển khai và kiểm thử cô lập. Kế thừa [ADR-026](ADR-026-adamic-adar-recommendations.md).

Truy vấn cũ kiểm tra cùng một đích trên từng đường ba bước và từng vượt giới hạn 3 giây trên SNAP. Cả B0 và B2 dùng chung phần này. Bỏ ba bước làm giảm độ phủ. Cắt theo kích thước trang có thể làm sai phân trang sau khi lọc quyền.

Giữ nguyên hai bước, giới hạn 500, phiên bản thuật toán và kiểm tra cuối tại PostgreSQL. Với mỗi cầu nối thứ hai hợp lệ, đếm số đường hai bước tới nó rồi mở rộng một lần và cộng số đường theo đích. Kiểm tra quyền của từng cầu nối trước khi sử dụng, lọc đích sau khi cộng. Trong đồ thị FRIEND đơn vô hướng, một đường lặp đỉnh dài ba chỉ có thể quay lại người xem hoặc kết thúc ở bạn trực tiếp, đều bị loại. Không dùng thuộc tính cho phép nhận gợi ý của đích để lọc cầu nối.

Quyết định giữ thay đổi dựa trên [đặc tả](../specs/user/friend-recommendation-validation-plan.md). Đối chiếu với số đường tính bằng NumPy, kiểm tra chính sách và so p95 trước/sau. Nếu sai thứ tự hoặc quyền, khôi phục truy vấn cũ cho cả hai thuật toán. Đổi B2 về B0 chỉ thay xếp hạng hai bước.

Khi cache chưa sẵn, Flutter hiện yêu cầu người dùng tự tải lại. Giữ API bất đồng bộ, bổ sung tối đa ba lần đọc lại có khoảng nghỉ tăng dần trên trang đầu đang chờ. Giữ thao tác thử lại thủ công. Không tự tải khi bảo trì, chưa có bạn hoặc chuyển khỏi mục gợi ý.

Đo Gateway với cache sẵn cho thấy p95 B2 trang 20 là 81,09 ms so với 63,32 ms ở B0. Cả hai gọi một giao dịch PostgreSQL cho mỗi mục để lấy bạn chung. Với danh sách gợi ý, gom các kiểm tra cuối vào một câu lệnh có cùng ảnh chụp dữ liệu, chỉ lấy mẫu bạn chung được cả Neo4j và PostgreSQL xác nhận. Giữ nguyên truy vấn chi tiết để đối chiếu, giữ nguyên luồng tìm kiếm và hồ sơ. Không lưu cache thông tin quyền riêng tư.

[Kết quả](../reports/2026-12-16-snap-b0-b2.md) xác nhận khớp 3.826.502 vị trí. Giữ thay đổi cho cả hai bản. P95 trang 20 sau tối ưu là 50,94 ms ở B2 và 35,04 ms ở B0. B2 chưa đạt ngưỡng tương đối nên không thay mặc định.
