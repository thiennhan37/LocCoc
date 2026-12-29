# Báo cáo đánh giá cục bộ

Thư mục này chứa báo cáo, bảng số liệu và kết quả benchmark cục bộ. Các script vẫn đọc hoặc ghi kết quả tại đây. Git chỉ theo dõi tệp hướng dẫn này trong thư mục.

- [Đánh giá gợi ý bạn bè](../../evaluation/friend_recommendation/README.md)
- [Đánh giá tìm kiếm ảnh](../../evaluation/image_search/README.md)

Một số lệnh phát lại cần các bản đối chứng của lần đo trước. Nếu dùng bản clone mới, khôi phục đúng tệp được lệnh yêu cầu từ bản sao cục bộ của bạn hoặc từ commit `3078463`. Ví dụ sau khôi phục manifest đối chứng, chỉ vào working tree.

```powershell
git restore --source=3078463 --worktree -- docs/reports/2026-12-13-adamic-adar.json
```
