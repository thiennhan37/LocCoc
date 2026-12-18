# LocCoc · So sánh tìm kiếm ảnh trước và sau khi đủ chỉ mục

Ngày 14/12/2026 · snap_demo_044 · [Đối chứng](2026-12-14-demo-044-search-50.md) · [Dữ liệu đầy đủ](2026-12-14-demo-044-search-50-hybrid.json)

Trước: 30/50 ảnh sẵn sàng, cả 82 câu chỉ dùng metadata do hết hạn mức cục bộ. Sau: 50/50 ảnh sẵn sàng, 82/82 câu qua Gateway ở chế độ hybrid, semanticStatus=available. Đối chiếu SHA-256 cả 50 ảnh, đúng album và nhãn gốc. Giữ nguyên limit=50, thêm requireSemantic=true để không tính tìm kiếm dự phòng. Đây là phép so sánh hai trạng thái hệ thống, không tách riêng tác động của việc thêm 20 chỉ mục khỏi việc bật lại tìm kiếm ngữ nghĩa.

| Chỉ số | Trước | Sau | Chênh lệch (điểm %) |
|---|---:|---:|---:|
| Top-1 · chung | 34/72 (47,2%) | 71/72 (98,6%) | +51,4 |
| Top-1 · Việt | 19/36 (52,8%) | 36/36 (100,0%) | +47,2 |
| Top-1 · Anh | 15/36 (41,7%) | 35/36 (97,2%) | +55,6 |
| Top-1 · chủ thể | 32/40 (80,0%) | 40/40 (100,0%) | +20,0 |
| Top-1 · chủ thể Việt | 17/20 (85,0%) | 20/20 (100,0%) | +15,0 |
| Top-1 · chủ thể Anh | 15/20 (75,0%) | 20/20 (100,0%) | +25,0 |
| Top-1 · chi tiết | 2/32 (6,3%) | 31/32 (96,9%) | +90,6 |
| Top-1 · chi tiết Việt | 2/16 (12,5%) | 16/16 (100,0%) | +87,5 |
| Top-1 · chi tiết Anh | 0/16 (0,0%) | 15/16 (93,8%) | +93,8 |
| Hit@5 · Chung | 36/72 (50,0%) | 71/72 (98,6%) | +48,6 |
| Recall@5 trung bình · Chung | 45,7% | 97,6% | +51,9 |
| Precision toàn danh sách · Chung | 86/124 (69,4%) | 132/4100 (3,2%) | -66,1 |
| Recall toàn danh sách · Chung | 86/132 (65,2%) | 132/132 (100,0%) | +34,8 |
| Trả rỗng đúng · Chung | 8/10 (80,0%) | 0/10 (0,0%) | -80,0 |
| Trả rỗng sai · Chung | 36/72 (50,0%) | 0/72 (0,0%) | -50,0 |
| Hit@5 · Việt | 21/36 (58,3%) | 36/36 (100,0%) | +41,7 |
| Recall@5 trung bình · Việt | 52,7% | 99,0% | +46,3 |
| Precision toàn danh sách · Việt | 46/79 (58,2%) | 66/2050 (3,2%) | -55,0 |
| Recall toàn danh sách · Việt | 46/66 (69,7%) | 66/66 (100,0%) | +30,3 |
| Trả rỗng đúng · Việt | 4/5 (80,0%) | 0/5 (0,0%) | -80,0 |
| Trả rỗng sai · Việt | 15/36 (41,7%) | 0/36 (0,0%) | -41,7 |
| Hit@5 · Anh | 15/36 (41,7%) | 35/36 (97,2%) | +55,6 |
| Recall@5 trung bình · Anh | 38,8% | 96,2% | +57,4 |
| Precision toàn danh sách · Anh | 40/45 (88,9%) | 66/2050 (3,2%) | -85,7 |
| Recall toàn danh sách · Anh | 40/66 (60,6%) | 66/66 (100,0%) | +39,4 |
| Trả rỗng đúng · Anh | 4/5 (80,0%) | 0/5 (0,0%) | -80,0 |
| Trả rỗng sai · Anh | 21/36 (58,3%) | 0/36 (0,0%) | -58,3 |

Top-1 và Hit@5 tính trên 72 câu có đáp án. Recall@5 là trung bình theo câu. Precision và recall toàn danh sách cộng dồn trên cả 82 câu, tính cả ảnh thừa của 10 câu không có đáp án. “sushi” có trong cả hai ngôn ngữ. Kết quả phản ánh bộ ảnh có thẻ song ngữ, không phải toàn bộ dữ liệu thực tế.

**Lưu ý:** Mỗi câu hybrid trả đủ 50/50 ảnh, kể cả các câu không có đáp án. Recall toàn danh sách do đó mặc nhiên bằng 100%, không chứng minh tìm kiếm chính xác hơn. Hãy ưu tiên Top-1, Hit@5, Recall@5 và khả năng trả rỗng đúng.

## Thay đổi theo từng câu

- Top-1 từ sai sang đúng (37): chó (vi), library (en), rừng (vi), bánh kẹp thịt (vi), hamburger (en), red fox (en), chocolate cake (en), portrait of a woman (en), người đàn ông mặc áo đen (vi), đoàn đua xe đạp (vi), group of racing cyclists (en), chó con trên nền cam (vi), puppy on an orange background (en), mèo đen trắng (vi), black and white cat (en), hai tách cà phê (vi), two cups of coffee (en), lá dương xỉ (vi), fern leaves (en), hoa tulip hồng (vi), pink tulip (en), đường nhựa giữa núi đá (vi), asphalt road through rocky hills (en), thung lũng núi (vi), mountain valley (en), giọt mưa trên kính (vi), raindrops on glass (en), micro trên sân khấu (vi), microphone with stage lights (en), lakeside cabin (en), neon street at night (en), cánh máy bay trên mây (vi), airplane wing above clouds (en), hai chiếc bánh burger (vi), two burgers (en), đĩa rau củ nhiều màu (vi), colorful vegetable salad (en).
- Top-1 từ đúng sang sai (0): không có.
- Câu không có đáp án: mới trả rỗng đúng: không có; mới trả nhầm: elephant (en), tàu hỏa (vi), đàn guitar (vi), guitar (en), chim cánh cụt (vi), penguin (en), khinh khí cầu (vi), hot air balloon (en).
- Hybrid trả thừa 3968 cặp câu–ảnh và bỏ sót 0 cặp, so với 38 và 46 trước đó.

## Vận hành

Độ trễ Gateway trên 82 phản hồi thành công: p50 2741 ms, p95 3217 ms (hạng gần nhất, không gồm thời gian chờ giới hạn phút). Số lần thử lại ghi trên các dòng thành công: 0 (gồm cả đăng nhập lại).

Nhịp đo thay đổi theo yêu cầu: ban đầu tối đa 5 lượt dịch + embedding/phút, sau câu 31 là 8, sau câu 34 đặt mức nội bộ không cản trở bài thử (28) và giãn khoảng 5 giây giữa các câu. Cửa sổ 60 giây nhiều nhất ghi 13 lần bắt đầu truy vấn thành công từ bài đo. Hai lần khởi động lại xóa cache trong bộ nhớ, giữ nguyên mô hình, cấu hình xếp hạng, số đếm Redis và toàn bộ phản hồi đã ghi.

Log AI dùng chung ghi 42 lần dịch không khả dụng trong phiên; khi đó dịch vụ có thể embedding trực tiếp câu gốc. Không xem số này là số truy vấn mất tìm kiếm ngữ nghĩa.

Bộ đếm Redis dùng chung trong ngày UTC: 173 trước khi lập chỉ mục, 194 sau khi đủ ảnh, 194 lúc bắt đầu đo, 344 sau truy vấn cuối. Đây là số lượt hệ thống giữ chỗ, không phải hóa đơn Gemini. Dịch, embedding và cache có thể khiến mỗi câu tốn số lượt khác nhau. Mức tạm 500 hết hạn 07:00 ngày 15/12/2026 giờ Việt Nam; mức mặc định 100. Không thay cấu hình lâu dài.

## Thứ hạng từng truy vấn

Mỗi số là thứ tự ảnh. Chỉ hiển thị tối đa 5 kết quả đầu, thứ hạng đầy đủ nằm trong JSON. Dấu — nghĩa là rỗng.

| Ngôn ngữ | Câu | Đáp án | Trước | Sau |
|---|---|---|---|---|
| vi | mèo | 11, 12, 21, 39 | 11, 12, 21, 39 | 11, 12, 21, 39, 22 |
| en | cat | 11, 12, 21, 39 | 11, 12, 21, 23, 39 | 11, 12, 21, 39, 23 |
| vi | chó | 9, 10, 24, 40 | 4, 5, 9, 10, 13 | 9, 10, 24, 18, 40 |
| en | dog | 9, 10, 24, 40 | 9, 10, 24, 40 | 9, 24, 10, 40, 11 |
| vi | xe đạp | 4, 5, 6 | 4, 5, 6 | 6, 4, 5, 43, 24 |
| en | bike | 4, 5, 6 | 4, 5, 6 | 6, 4, 5, 24, 7 |
| vi | ô tô | 7, 8 | 7, 8 | 7, 8, 19, 11, 24 |
| en | car | 7, 8 | 7, 8 | 7, 8, 19, 11, 24 |
| vi | đồ ăn | 17, 18, 25, 34, 35, 36, 37, 38 | 17, 18, 25, 34, 35 | 17, 18, 34, 25, 35 |
| en | food | 17, 18, 25, 34, 35, 36, 37, 38 | 17, 18, 25, 34, 35 | 17, 18, 34, 25, 35 |
| vi | cà phê | 13, 14, 22 | 13, 14, 22 | 13, 22, 14, 18, 11 |
| en | coffee | 13, 14, 22 | 13, 14, 22 | 13, 22, 14, 18, 11 |
| vi | hoa | 16, 26 | 16, 26 | 26, 16, 22, 9, 11 |
| en | flowers | 16, 26 | 16, 26 | 26, 16, 9, 22, 15 |
| vi | bãi biển | 23, 50 | 23, 50 | 23, 50, 40, 49, 26 |
| en | beach | 23, 50 | 23, 50 | 23, 50, 40, 49, 26 |
| vi | bóng đá | 30 | 30 | 30, 20, 26, 42, 7 |
| en | soccer | 30 | 30 | 30, 26, 22, 20, 13 |
| vi | thư viện | 29 | 29 | 29, 11, 43, 20, 26 |
| en | library | 29 | — | 29, 11, 43, 20, 26 |
| vi | rừng | 32, 33 | 20, 32, 33, 1, 2 | 32, 20, 33, 9, 3 |
| en | forest | 32, 33 | 32, 33 | 32, 33, 15, 20, 22 |
| vi | máy bay | 47, 48 | 47, 48 | 47, 48, 43, 46, 42 |
| en | airplane | 47, 48 | 47, 48 | 47, 48, 43, 20, 42 |
| vi | tháp Eiffel | 42, 43 | 42, 43 | 42, 43, 20, 47, 29 |
| en | Eiffel Tower | 42, 43 | 42, 43 | 43, 42, 47, 29, 20 |
| vi | sushi | 36, 37 | 36, 37 | 36, 37, 18, 17, 22 |
| en | sushi | 36, 37 | 36, 37 | 36, 37, 18, 17, 22 |
| vi | bánh kẹp thịt | 34, 35 | — | 35, 34, 18, 17, 25 |
| en | hamburger | 34, 35 | — | 34, 35, 18, 36, 17 |
| vi | cáo đỏ | 41 | 41 | 41, 12, 24, 10, 40 |
| en | red fox | 41 | — | 41, 12, 24, 10, 40 |
| vi | sóng biển | 23, 49, 50 | 49, 3, 42 | 49, 3, 42, 50, 23 |
| en | ocean waves | 23, 49, 50 | 49 | 49, 50, 23, 40, 26 |
| vi | bánh kem sô cô la | 38 | 38 | 38, 34, 22, 18, 35 |
| en | chocolate cake | 38 | — | 38, 22, 13, 18, 34 |
| vi | chân dung nữ | 2, 3 | 2 | 2, 3, 16, 1, 11 |
| en | portrait of a woman | 2, 3 | — | 3, 2, 16, 17, 20 |
| vi | tòa nhà cao tầng | 44, 46 | 44, 46 | 46, 44, 43, 42, 29 |
| en | skyscrapers | 44, 46 | 44, 46 | 44, 46, 43, 45, 42 |
| vi | người đàn ông mặc áo đen | 1 | — | 1, 20, 8, 3, 2 |
| en | man in a black shirt | 1 | — | 20, 22, 43, 2, 8 |
| vi | đoàn đua xe đạp | 4 | — | 4, 6, 5, 29, 43 |
| en | group of racing cyclists | 4 | — | 4, 5, 6, 22, 17 |
| vi | chó con trên nền cam | 10 | — | 10, 24, 9, 40, 26 |
| en | puppy on an orange background | 10 | — | 10, 24, 9, 40, 26 |
| vi | mèo đen trắng | 21 | — | 21, 11, 39, 12, 40 |
| en | black and white cat | 21 | — | 21, 11, 39, 12, 22 |
| vi | hai tách cà phê | 22 | — | 22, 13, 20, 26, 18 |
| en | two cups of coffee | 22 | — | 22, 13, 20, 26, 18 |
| vi | lá dương xỉ | 15 | — | 15, 22, 26, 18, 20 |
| en | fern leaves | 15 | — | 15, 22, 26, 18, 32 |
| vi | hoa tulip hồng | 16 | — | 16, 9, 26, 22, 24 |
| en | pink tulip | 16 | — | 16, 9, 26, 22, 45 |
| vi | đường nhựa giữa núi đá | 19 | — | 19, 20, 32, 31, 6 |
| en | asphalt road through rocky hills | 19 | — | 19, 20, 32, 6, 26 |
| vi | thung lũng núi | 20, 31 | — | 20, 31, 19, 26, 32 |
| en | mountain valley | 20, 31 | — | 20, 31, 19, 26, 32 |
| vi | giọt mưa trên kính | 27 | — | 27, 26, 22, 38, 11 |
| en | raindrops on glass | 27 | — | 27, 49, 26, 22, 38 |
| vi | micro trên sân khấu | 28 | — | 28, 20, 22, 4, 45 |
| en | microphone with stage lights | 28 | — | 28, 11, 27, 7, 45 |
| vi | nhà gỗ bên hồ | 31 | 31 | 31, 22, 18, 32, 36 |
| en | lakeside cabin | 31 | — | 31, 6, 22, 32, 26 |
| vi | phố đêm đèn neon | 45 | 45 | 45, 27, 28, 7, 8 |
| en | neon street at night | 45 | — | 45, 27, 28, 19, 7 |
| vi | cánh máy bay trên mây | 47 | — | 47, 49, 48, 20, 26 |
| en | airplane wing above clouds | 47 | — | 47, 49, 48, 20, 26 |
| vi | hai chiếc bánh burger | 35 | — | 35, 34, 18, 22, 36 |
| en | two burgers | 35 | — | 35, 34, 18, 36, 22 |
| vi | đĩa rau củ nhiều màu | 17 | — | 17, 18, 36, 25, 22 |
| en | colorful vegetable salad | 17 | — | 17, 18, 25, 34, 36 |
| vi | voi | — | 12 | 12, 18, 41, 6, 17 |
| en | elephant | — | — | 6, 18, 24, 29, 41 |
| vi | tàu hỏa | — | — | 43, 6, 29, 22, 47 |
| en | train | — | 27, 32, 50 | 27, 32, 50, 43, 6 |
| vi | đàn guitar | — | — | 11, 28, 6, 12, 13 |
| en | guitar | — | — | 11, 28, 6, 12, 13 |
| vi | chim cánh cụt | — | — | 21, 22, 24, 29, 41 |
| en | penguin | — | — | 21, 22, 24, 29, 41 |
| vi | khinh khí cầu | — | — | 43, 42, 47, 20, 26 |
| en | hot air balloon | — | — | 43, 47, 20, 42, 26 |
