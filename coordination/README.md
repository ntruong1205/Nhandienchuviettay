# Phối hợp giữa hai thành viên và các agent

1. Tìm mã việc và người phụ trách trong [bảng công việc](tasks.md). Đọc [kế hoạch](../docs/ke-hoach.md) để biết việc nào có thể triển khai song song.
2. Làm việc trên nhánh của nhiệm vụ. Khi cần trao đổi hoặc bàn giao, tạo `handoffs/<ma-viec>-<mo-ta>.md` từ [mẫu](handoffs/mau.md) và dẫn file trong PR hoặc GitHub Issue. Dùng comment của PR hoặc Issue khi cần báo cho người nhận trước khi merge.
3. Ghi thay đổi và kết quả kiểm thử của từng thành viên trong [bàn giao chung](handoffs/HANDOVER.md). Người còn lại đọc bàn giao, thử các bước được ghi và phản hồi trong PR. Sau khi merge, cập nhật trạng thái công việc và dẫn PR tương ứng.

Các file Markdown lưu ngữ cảnh giữa những phiên làm việc. Agent đọc thay đổi khi đồng bộ nhánh và mở lại bảng công việc hoặc file bàn giao.
