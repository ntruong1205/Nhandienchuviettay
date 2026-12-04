# Bàn giao công việc nhóm

Mỗi thành viên thêm một dòng vào phần của mình sau khi có thay đổi cần bàn giao. Ghi rõ phần đã làm, đường dẫn file đã sửa và ít nhất một nhánh, commit hoặc PR để người còn lại mở được thay đổi. Đặt cập nhật mới nhất lên trên và giữ lại các dòng cũ để tra cứu.

Dùng mã việc và trạng thái từ [bảng công việc](../tasks.md). Ở cột kiểm thử, ghi lệnh hoặc thao tác đã chạy và kết quả thực tế. Khi thay đổi liên quan đến ML Kit, ghi thêm thiết bị hoặc máy ảo Android đã thử. Nếu chưa chạy, ghi `Chưa chạy`. Với phần bàn giao dài, dùng [mẫu chi tiết](mau.md) rồi dẫn vào dòng tương ứng.

## Thành viên 1 · Camera và OCR chữ viết tay

| Ngày | Mã việc và trạng thái | Đã làm và file đã sửa | Nhánh, PR hoặc commit | Kiểm thử | Việc tiếp theo hoặc vướng mắc |
| --- | --- | --- | --- | --- | --- |
| | | Chưa có cập nhật | | | |

## Thành viên 2 · Chính tả trong câu

| Ngày | Mã việc và trạng thái | Đã làm và file đã sửa | Nhánh, PR hoặc commit | Kiểm thử | Việc tiếp theo hoặc vướng mắc |
| --- | --- | --- | --- | --- | --- |
| | | Chưa có cập nhật | | | |

## Công việc chung

| Ngày | Mã việc và trạng thái | Đã làm và file đã sửa | Nhánh, PR hoặc commit | Kiểm thử | Việc tiếp theo hoặc vướng mắc |
| --- | --- | --- | --- | --- | --- |
| 04/12/2026 | OCR-01 · Chờ review | Chuyển từ canvas và dịch sang camera, OCR ảnh tiếng Việt và gợi ý chính tả bằng Dart. Cập nhật `lib/app/`, `lib/features/`, `pubspec.yaml`, kế hoạch, kiến trúc và bộ kiểm thử. | `feat/ocr-01-camera-ocr` | Định dạng Dart và phân tích đạt. 6 kiểm thử đạt. APK debug đóng gói và kiểm tra metadata với thiết lập tạm giữ ký hiệu native do NDK cục bộ thiếu `llvm-strip`. Chưa thử trên camera Android thật. | Thành viên 1 thử ảnh giấy thật và đo CER. Thành viên 2 mở rộng quy tắc chính tả và đo gợi ý sai. |
| 04/12/2026 | COORD-01 · Chờ review | Tạo nhật ký `coordination/handoffs/HANDOVER.md`, dẫn từ `coordination/README.md`, thêm yêu cầu cập nhật bàn giao trong `AGENTS.md` và ghi trạng thái tại `coordination/tasks.md`. | `feat/coord-01-handover` | Đạt `dart format`, `flutter analyze` và `flutter test`. | Review hướng dẫn và mục bàn giao chung. |

## Mốc khởi tạo trước khi đổi đề tài · 04/12/2026

- Nhánh `main` đã có khung Flutter Android, màn hình khởi động, giao diện Dart cho nhận diện, chính tả và dịch, cùng kế hoạch hai thành viên. [Commit khởi tạo `9da965e`](https://github.com/ntruong1205/Nhandienchuviettay/commit/9da965e5ccdbcdabb3448f0481994cdaae737f66)
- Cấu hình Android đã xử lý lỗi cache Kotlin khi project và cache Pub nằm trên hai ổ Windows khác nhau. [Commit `942dfda`](https://github.com/ntruong1205/Nhandienchuviettay/commit/942dfda808999098df6288d9a87d5a6de6260a9b)
- Kiểm tra phiên bản khởi tạo khi lập file bàn giao. `dart format`, `flutter analyze` và `flutter test` đều đạt.
