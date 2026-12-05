# OCR chữ viết tay tiếng Việt

Đồ án mobile Flutter cho hai thành viên. Người dùng chụp ảnh chữ viết tay tiếng Việt trên giấy, xem văn bản OCR và duyệt gợi ý sửa chính tả theo ngữ cảnh cụm từ trong câu.

Bản thử nghiệm có luồng chụp ảnh, nhận diện, chỉnh sửa và sao chép văn bản. Bộ chính tả hiện dùng một danh sách quy tắc cụm từ viết bằng Dart. Ví dụ, ứng dụng gợi ý sửa “Em là học xinh.” thành “Em là học sinh.” và giữ “Bạn ấy rất xinh.”.

Mã tính năng của nhóm viết bằng Dart. `image_picker` mở camera hệ thống và `google_mlkit_text_recognition` chạy OCR trên thiết bị qua plugin Flutter. Chất lượng nhận diện nét viết tay cần được đo trên ảnh thực tế.

## Chạy trên Android

Dùng Flutter 3.47.9 trở lên, Android SDK 36, Android NDK đầy đủ và JDK 17 trở lên. Để kiểm tra ảnh chữ viết tay, kết nối thiết bị Android có camera, từ API 24.

```bash
flutter doctor
flutter pub get
# Tạo file assets/models/spelling_best_int8.onnx (~30.6 MB, chưa commit lên git)
python tools/export_spelling_onnx.py
flutter run
```

Chọn **Chụp ảnh chữ viết tay**, chụp một câu tiếng Việt trên giấy rồi xem văn bản OCR. Chọn từng gợi ý nếu phù hợp hoặc sửa trực tiếp trong ô văn bản. Khi đã sửa tay, bấm **Kiểm tra chính tả** để tính lại gợi ý.

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

## Cấu trúc

```text
lib/
├── app/                       # Màn hình OCR và duyệt chính tả
├── features/
│   ├── recognition/           # Camera và OCR ảnh
│   └── spelling/              # Gợi ý theo ngữ cảnh cụm từ bằng Dart
└── main.dart
android/                       # Cấu hình Android của Flutter
test/                          # Kiểm thử luồng và quy tắc chính tả
docs/                          # Kế hoạch và kiến trúc
coordination/                  # Bảng việc và bàn giao
```

- [Kế hoạch cho hai thành viên](docs/ke-hoach.md)
- [Kiến trúc và quy ước tích hợp](docs/kien-truc.md)
- [Bảng công việc](coordination/tasks.md) và [nhật ký bàn giao](coordination/handoffs/HANDOVER.md)
