# Nhận diện chữ viết tay tiếng Việt

Đồ án mobile cho hai thành viên, dùng Dart và Flutter. Người dùng viết trực tiếp trên màn hình, duyệt gợi ý chính tả và có thể dịch tiếng Việt sang tiếng Anh sau khi chốt nội dung.

Commit khởi tạo gồm project Android, màn hình khởi động và các giao diện Dart để hai thành viên triển khai song song. Canvas, adapter ML Kit và bộ gợi ý chính tả được phân công trong bảng công việc.

## Chạy project

Cài Flutter 3.47.9 trở lên, Android SDK 36 và JDK 17. Kết nối điện thoại Android từ API 24 hoặc mở máy ảo Android có Google APIs.

```bash
flutter doctor
flutter pub get
flutter run
```

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

## Cấu trúc

```text
lib/
├── app/                       # Điểm kết nối giao diện và dịch vụ
├── features/
│   ├── recognition/domain/   # Nét viết và giao diện nhận diện
│   ├── spelling/domain/      # Gợi ý và giao diện chính tả
│   └── translation/domain/   # Giao diện dịch Việt → Anh
└── main.dart
android/                       # Cấu hình Android
test/                          # Kiểm tra Flutter
docs/                          # Kế hoạch và kiến trúc
coordination/                  # Bảng việc và bàn giao giữa agent
```

- [Kế hoạch cho hai thành viên](docs/ke-hoach.md)
- [Kiến trúc và quy ước tích hợp](docs/kien-truc.md)
- [Cách phối hợp](coordination/README.md) và [bảng công việc](coordination/tasks.md)
