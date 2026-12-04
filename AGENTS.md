# Làm việc trong repo

- Đọc `README.md`, `docs/ke-hoach.md` và `coordination/tasks.md` trước khi nhận việc.
- Mỗi nhiệm vụ có mã và người phụ trách. Dùng nhánh `feat/<ma-viec>-<mo-ta>` và ghi mã việc trong PR.
- Đọc quy ước tích hợp trong `docs/kien-truc.md` trước khi sửa các kiểu hoặc giao diện Dart dùng chung. Thống nhất thay đổi với người phụ trách phần còn lại trước khi sửa.
- Đặt yêu cầu phối hợp, kết quả kiểm thử và phần bàn giao vào `coordination/handoffs/` theo mẫu. Cập nhật dòng nhiệm vụ của mình trong `coordination/tasks.md` khi đổi trạng thái.
- Kiểm tra bằng `dart format`, `flutter analyze` và `flutter test`. Ghi thêm kết quả chạy Android cho thay đổi chạm đến ML Kit.
