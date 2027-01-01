# Dữ liệu tổng hợp kiểm duyệt bình luận LocCoc v3

Thí nghiệm train tiếp từ epoch 2 đưa cả [CSV 3.000 mẫu](loccoc_moderation_train_v3.csv) vào train. [LocCoc-HSD v1.0](../../docs/specs/vihsd-loccoc.md#loccoc-hsd-v10) chia lô này theo nhóm thành 2.400 câu train, 300 validation và 300 test. Tệp dùng UTF-8 có BOM, hai cột `free_text,label_id` và một bình luận trên mỗi dòng. Đây là lô mới, không bao gồm v1 hoặc v2.

| Nhãn | Tổng | Không dấu | Đánh dấu khó |
|---|---:|---:|---:|
| 0 CLEAN | 300 | 60 | 180 (60%) |
| 1 OFFENSIVE | 1.500 | 300 | 945 (63%) |
| 2 HATE | 1.200 | 240 | 544 (45,3%) |

## Cách đọc hai bảng rà soát

[Bảng rà soát](loccoc_v3_review.csv) dùng `sample_id` đếm từ 1, bỏ qua dòng tiêu đề. Cột `hard_case` ghi một tình huống được chủ ý đưa vào khi soạn mẫu. Ô trống nghĩa là mẫu không được tính vào số câu khó ở bảng trên. Nhãn và độ khó do AI đề xuất, chưa được người gán nhãn độc lập xác nhận.

- CLEAN gồm chê mạnh (`phe_binh`), phủ định hoặc bênh vực (`phu_dinh`), kể lại việc bị chửi (`bao_cao`) và từ dễ hiểu nhầm (`da_nghia`).
- OFFENSIVE gồm chửi đổng (`chui_dong`), than vãn (`than_van`), kể chuyện (`ke_chuyen`), trò chuyện với bạn (`ke_voi_ban`) và chê sự vật trong cặp đối chiếu (`doi_chieu`). Người nghe câu chuyện có thể được gọi là “mày”.
- HATE gồm công kích cá nhân hoặc nhóm. Câu khó được đánh dấu theo lối mỉa mai (`mia_mai`) hoặc hạ thấp đối tượng (`ha_thap`).

[Bảng 110 cặp](loccoc_v3_pairs.csv) chứa lại 220 câu đã có trong CSV chính. Dùng `pair_id` để đối chiếu và `offensive_id`, `hate_id` để tìm hai dòng gốc. Thay `nonhuman_reference` trong câu OFFENSIVE bằng `target` sẽ thu được câu HATE. Nếu chia dữ liệu, giữ hai câu cùng cặp trong một tập để tránh rò rỉ.

## Kiểm tra bản phát hành

- Có 1.690 từ mở đầu khác nhau khi bỏ phân biệt hoa thường và giữ dấu, mỗi từ tối đa ba lần. Sau khi bỏ dấu, chuyển đ thành d và chỉ giữ các chuỗi chữ cái a–z hoặc chữ số, không cụm năm đơn vị liên tiếp nào xuất hiện quá ba lần. Phép đếm này không phát hiện hết các câu cùng cấu trúc hoặc cùng ý.
- Không có câu trùng sau chuẩn hóa. Ngoài 110 cặp chủ ý, không cặp nào trong lô đạt 86/100 theo RapidFuzz `fuzz.ratio` trên văn bản đã chuẩn hóa. Đối chiếu với LocCoc v1, v2 và ba tập ViHSD ở revision `88e81b36ca376867640dad9df295e0f7d499ab80` cũng không có cặp đạt ngưỡng này.
- SHA-256 của CSV chính khi dùng LF và giữ BOM là `d52a7eee0a8b54dbcceecca225a5856a792f61e92f33e634fe0eda4b1feae78e`.
