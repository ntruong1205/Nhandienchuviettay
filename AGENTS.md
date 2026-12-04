# Làm việc trong repo

- Đọc `README.md`, `docs/ke-hoach.md`, `coordination/tasks.md` và [HANDOVER.md](coordination/handoffs/HANDOVER.md) trước khi nhận việc.
- Mỗi nhiệm vụ có mã và người phụ trách. Dùng nhánh `feat/<ma-viec>-<mo-ta>` và ghi mã việc trong PR.
- Đọc quy ước tích hợp trong `docs/kien-truc.md` trước khi sửa các kiểu hoặc giao diện Dart dùng chung. Thống nhất thay đổi với người phụ trách phần còn lại trước khi sửa.
- Kiểm tra bằng `dart format`, `flutter analyze` và `flutter test`. Ghi thêm kết quả chạy Android cho thay đổi chạm đến ML Kit.

## Bàn giao bắt buộc

- Trước khi kết thúc hoặc chuyển giao một nhiệm vụ đã nhận, agent phải thêm một dòng vào [HANDOVER.md](coordination/handoffs/HANDOVER.md), kể cả khi việc đang dở hoặc bị vướng. Ghi ở mục thành viên phụ trách. Với việc dùng chung của nhóm, ghi ở mục **Công việc chung**.
- Mỗi dòng ghi ngày, mã việc và trạng thái, phần đã làm và đường dẫn file đã sửa, nhánh hoặc commit hoặc PR, kết quả kiểm thử, cùng việc tiếp theo hoặc vướng mắc. Nếu chưa kiểm thử, ghi `Chưa chạy`.
- Cập nhật dòng tương ứng trong `coordination/tasks.md` khi đổi trạng thái. Khi cần mô tả chi tiết hoặc có yêu cầu phối hợp, tạo file từ [mẫu bàn giao](coordination/handoffs/mau.md) và dẫn file trong dòng vừa thêm.
