# OCR chữ viết tay tiếng Việt

Đồ án mobile Flutter cho hai thành viên. Người dùng chụp ảnh chữ viết tay tiếng Việt trên giấy, xem văn bản OCR và duyệt gợi ý sửa chính tả theo ngữ cảnh cụm từ trong câu.

Bản thử nghiệm có luồng chụp ảnh (`ScannerMode.base`), nhận diện chữ viết tay tiếng Việt offline (tiền xử lý khử lưới ô ly + PP-OCRv4 DBNet + VietOCR ONNX, tự fallback sang `google_mlkit_text_recognition`), chỉnh sửa realtime bằng mô hình chính tả ONNX kết hợp quy tắc cụm từ Dart và sao chép văn bản. Ví dụ, ứng dụng gợi ý sửa “Em là học xinh.” thành “Em là học sinh.” và giữ “Bạn ấy rất xinh.”.

Mã tính năng của nhóm viết bằng Dart. `google_mlkit_document_scanner` (dự phòng `image_picker`) mở giao diện chụp/chọn ảnh, còn `flutter_onnxruntime` chạy OCR chữ viết tay và kiểm tra chính tả hoàn toàn offline trên thiết bị. Chất lượng nhận diện nét viết tay cần được đo trên ảnh thực tế.

## Chạy trên Android

Dùng Flutter 3.47.9 trở lên, Android SDK 36, Android NDK đầy đủ và JDK 17 trở lên. Để kiểm tra ảnh chữ viết tay, kết nối thiết bị Android có camera, từ API 24.

```bash
flutter doctor
flutter pub get
# Tạo file assets/models/spelling_best_int8.onnx (~30.6 MB, chưa commit lên git)
python tools/export_spelling_onnx.py
# Nạp bộ model OCR chữ viết tay vietocr_htr_v2 vào assets/models/ocr/ (~76.5 MB VietOCR FP16 + 4.7 MB DBNet, chưa commit lên git)
python tools/setup_ocr_models.py
# Nếu không có thư mục vietocr_htr_v2/export/ cục bộ, dùng bản baseline từ HuggingFace:
# python tools/setup_ocr_models.py --source baseline
flutter run
```

Cờ tùy chọn OCR qua `--dart-define`: `OCR_MAX_LINE_ASPECT` (mặc định 16, `0` tắt cắt dòng) có tác dụng trong ứng dụng; `OCR_DESKEW` và `OCR_BEAM_WIDTH` hiện chưa có tác dụng (xem [kết quả đo OCR](docs/ocr-improvement/ket-qua.md)).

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
