# OCR chữ viết tay tiếng Việt

Đồ án mobile Flutter cho hai thành viên. Người dùng chụp ảnh chữ viết tay tiếng Việt trên giấy, xem văn bản OCR và duyệt gợi ý sửa chính tả theo ngữ cảnh cụm từ trong câu.

Bản thử nghiệm có luồng chụp ảnh (`ScannerMode.base`) và quét trực tiếp bằng camera, nhận diện chữ viết tay tiếng Việt offline (tiền xử lý khử lưới ô ly + PP-OCRv4 DBNet + VietOCR ONNX, tự fallback sang `google_mlkit_text_recognition`), dịch tùy chọn sang tiếng Anh trên máy (lần đầu cần mạng/Wi-Fi để tải mô hình dịch), chỉnh sửa realtime bằng mô hình chính tả ONNX kết hợp quy tắc cụm từ Dart và sao chép văn bản. Quét trực tiếp và dịch chưa kiểm chứng trên điện thoại thật. Ví dụ, ứng dụng gợi ý sửa “Em là học xinh.” thành “Em là học sinh.” và giữ “Bạn ấy rất xinh.”.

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
│   ├── live_ocr/              # Quét trực tiếp: khung ổn định, mỗi lúc một lần OCR
│   ├── recognition/           # Camera và OCR ảnh
│   ├── spelling/              # Gợi ý theo ngữ cảnh cụm từ bằng Dart
│   └── translation/           # Dịch sang tiếng Anh trên máy (tùy chọn)
└── main.dart
android/                       # Cấu hình Android của Flutter
test/                          # Kiểm thử luồng và quy tắc chính tả
docs/                          # Kế hoạch và kiến trúc
coordination/                  # Bảng việc và bàn giao
```

- [Kế hoạch cho hai thành viên](docs/ke-hoach.md)
- [Kiến trúc và quy ước tích hợp](docs/kien-truc.md)
- [Bảng công việc](coordination/tasks.md) và [nhật ký bàn giao](coordination/handoffs/HANDOVER.md)

## Tích hợp vào dự án khác

Phần này mô tả cách đưa màn OCR chữ viết tay vào một app Flutter khác. Các bước dưới đây đã được làm theo trên một app `flutter create` mới, chỉ Android, bản debug (xem [kết quả thử](docs/ocr-improvement/ket-qua.md), mục "Thử tích hợp vào dự án mới"). Chưa kiểm chứng trên điện thoại thật: camera, tốc độ quét, chất lượng nhận diện và dịch.

### Điều kiện

- Flutter 3.47.9 trở lên, Dart SDK `^3.13.7` (`environment` và `flutter` trong `pubspec.yaml` của repo này). App thử dùng Flutter 3.50.1 và `sdk: ^3.14.0`.
- Android: `minSdk` lấy từ `flutter.minSdkVersion`. Flutter SDK 3.50.1 đặt giá trị này là 24 (`FlutterExtension.kt`), chưa đo trên máy. Plugin camera cần ít nhất 23.
- iOS: chưa hỗ trợ. Repo không có thư mục `ios/`; chưa thử iOS.

### Cách tích hợp: sao chép mã

Đây là cách đã thử và được hỗ trợ. Không dùng `path:` dependency, xem mục cuối.

**Bước 1. Sao chép mã vào `lib/` của app**

- `lib/handwriting_ocr.dart` (barrel công khai)
- toàn bộ thư mục `lib/app/`
- các thư mục `lib/features/recognition/`, `lib/features/spelling/`, `lib/features/live_ocr/`, `lib/features/translation/`

Không cần `lib/main.dart` và `test/`. Barrel chỉ import các file trên, đã kiểm tra bằng cách đọc các câu `import`. `lib/features/recognition/data/vietocr_beam_search.dart` không file nào trong `lib/` import (một file trong `test/` có import), có thể bỏ.

**Bước 2. Thêm dependencies** vào mục `dependencies:` của `pubspec.yaml` (cùng phiên bản với repo này), rồi chạy `flutter pub get`:

```yaml
  camera: ^0.12.2
  flutter_onnxruntime: ^1.10.0
  google_mlkit_document_scanner: ^0.7.2
  google_mlkit_text_recognition: ^1.0.3
  google_mlkit_translation: ^1.0.3
  image: ^4.3.0
  image_picker: ^1.2.4
  unorm_dart: ^0.3.4
```

**Bước 3. Model và khai báo asset**

Code đọc model bằng đường dẫn cố định, nên đặt đúng các file sau trong `assets/models/` của app:

```text
assets/models/spelling_best_int8.onnx
assets/models/word_vocab.json
assets/models/char_vocab.json
assets/models/ocr/ch_PP-OCRv4_det_infer.onnx
assets/models/ocr/vietocr_encoder_fp16.onnx
assets/models/ocr/vietocr_decoder_fp16.onnx
assets/models/ocr/vietocr_vocab.txt
```

Khai báo trong mục `flutter:` của `pubspec.yaml`:

```yaml
flutter:
  assets:
    - assets/models/spelling_best_int8.onnx
    - assets/models/word_vocab.json
    - assets/models/char_vocab.json
    - assets/models/ocr/ch_PP-OCRv4_det_infer.onnx
    - assets/models/ocr/vietocr_encoder_fp16.onnx
    - assets/models/ocr/vietocr_decoder_fp16.onnx
    - assets/models/ocr/vietocr_vocab.txt
```

Lấy các file theo nguồn sau:

- Bốn file OCR (ba `.onnx` và vocab): trong repo này chạy `python tools/setup_ocr_models.py --source baseline`. Script tải từ HuggingFace, khoảng 82 MB cho ba file `.onnx`, và ghi vào `assets/models/ocr/` (có thể đổi bằng `--out-dir`). Không dùng mặc định `--source v2` vì nó cần thư mục `vietocr_htr_v2/export/` không có trong git. Lưu ý với `vietocr_vocab.txt`: script so kích thước với 701 byte, còn bản checkout Windows của repo (CRLF) là 933 byte nên script luôn tải lại và ghi đè. Sau khi chạy, khôi phục file bằng `git checkout -- assets/models/ocr/vietocr_vocab.txt` ở repo gốc, rồi mới chép sang app.
- `word_vocab.json`, `char_vocab.json`, `vietocr_vocab.txt`: có trong git, chép từ repo.
- `spelling_best_int8.onnx` (khoảng 30.6 MB): không có trong git (`.gitignore` chặn file này) và script không tải, nên bản clone mới không có. Lấy file thật từ chủ dự án và đặt đúng đường dẫn trước khi build. `pubspec.yaml` khai báo file này là asset: nếu thiếu, `flutter build bundle` lỗi `No file or variants found for asset: assets/models/spelling_best_int8.onnx` (đã kiểm chứng). File này được tạo bởi `tools/export_spelling_onnx.py`, cần checkpoint `best_327000.pt` và repo `vietnamese_spell_correction` ở cạnh repo này. File trong repo này hiện là 0 byte.
- Nếu chưa có model chính tả thật, đặt một file 0 byte đúng đường dẫn trên trước khi build để app dựng được. Khi đó chỉ có chính tả theo quy tắc. Đọc mã (`hybrid_offline_spelling_corrector.dart`): `suggestWithOptions` chờ `Future.wait` của cả quy tắc và AI, nên gợi ý đầu tiên chờ đến khi lần nạp model AI lỗi xong (thời gian chưa đo; `aiTimeout` mặc định 20 giây). Sau lỗi đó `isAiAvailable` thành `false`; lúc khởi tạo nó là `true`. Chưa chạy trên thiết bị.

**Bước 4. Android**

- Thêm quyền camera vào `android/app/src/main/AndroidManifest.xml`, trước thẻ `<application>`:

```xml
<uses-permission android:name="android.permission.CAMERA"/>
```

  Plugin camera (`camera_android_camerax` 0.7.6+4) khai báo `CAMERA`, `RECORD_AUDIO` và `WRITE_EXTERNAL_STORAGE` (giới hạn `maxSdkVersion` 28) trong manifest của nó. Build debug thử cho thấy các quyền này được gộp vào app. Manifest gộp debug còn có `READ_EXTERNAL_STORAGE`, nhưng không plugin nào trong pub cache khai báo nó, nên chưa xác định nguồn. App không ghi âm, nhưng chưa thử gỡ `RECORD_AUDIO`.
- Thư viện dịch ML Kit (`com.google.mlkit:translate` 17.0.3) khai báo `INTERNET` và `ACCESS_NETWORK_STATE` trong AAR của nó, nên được gộp tự động.
- `minSdk`: app tích hợp phải bảo đảm `minSdk` ≥ 23 (plugin camera). Repo này đặt `maxOf(flutter.minSdkVersion, 21)` trong `android/app/build.gradle.kts`; giá trị ra 24 chỉ vì mặc định `flutter.minSdkVersion` của Flutter SDK 3.50.1 là 24. Với Flutter SDK khác, kiểm tra lại giá trị này.
- Lỗi AGP đã biết: `android/settings.gradle.kts` của repo này ghim Android Gradle Plugin 9.1.0 < 9.1.1 mà Flutter 3.50.1 yêu cầu. Theo ghi nhận trước đây (chưa chạy lại trong lần thử này), bản build đầy đủ bị chặn bởi kiểm tra phụ thuộc của Flutter. Cờ `--android-skip-build-dependency-validation` bỏ qua kiểm tra đó. Lần thử trên app mới dùng AGP 9.3.1 và đã build với cờ này. Chưa thử build không có cờ trên app đó.
- Bản release: chưa kiểm chứng, và không hứa bản release chạy được. Flutter Gradle plugin bật minify cho bản release (`FlutterPlugin.kt`). Repo này có `android/app/proguard-rules.pro` giữ lớp ONNX Runtime, nhưng app tích hợp phải tự khai báo file này trong `buildTypes.release` nếu bật minify.

**Bước 5. Xóa test mặc định**

`flutter create` tạo `test/widget_test.dart` gọi `MyApp`, tên không còn tồn tại trong app. Xóa file này hoặc thay bằng test của bạn. Nếu giữ nguyên, `flutter analyze` báo lỗi.

**Bước 6. Đặt màn OCR vào một route**

`HandwritingOcrPage` không tự tạo `MaterialApp`. Phải đặt nó dưới một `MaterialApp`, hoặc dưới widget có `ScaffoldMessenger` và `Theme`, vì nút sao chép gọi `ScaffoldMessenger.of(context)`.

Đoạn mã dưới đây đã được `flutter analyze` trong app thử (0 lỗi). Thay `ten_app` bằng tên package trong `pubspec.yaml` của bạn:

```dart
import 'package:flutter/material.dart';
import 'package:ten_app/handwriting_ocr.dart';

void main() => runApp(const MaterialApp(home: OcrEntry()));

class OcrEntry extends StatelessWidget {
  const OcrEntry({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const OcrRoute()),
          ),
          child: const Text('Mở OCR'),
        ),
      ),
    );
  }
}

/// Dependencies thật: camera, ML Kit, VietOCR ONNX, chính tả và dịch.
class OcrRoute extends StatefulWidget {
  const OcrRoute({super.key});

  @override
  State<OcrRoute> createState() => _OcrRouteState();
}

class _OcrRouteState extends State<OcrRoute> {
  // Tạo một lần trong State: production() dựng model và plugin, không tạo lại mỗi lần build().
  final _deps = HandwritingOcrDependencies.production();

  @override
  Widget build(BuildContext context) {
    return HandwritingOcrPage(
      photos: _deps.photos,
      recognizer: _deps.recognizer,
      corrector: _deps.corrector,
      translator: _deps.translator,
    );
  }
}

/// Tự truyền dependencies, ví dụ để thử giao diện mà không cần camera hay model.
class FakeOcrRoute extends StatelessWidget {
  const FakeOcrRoute({super.key});

  @override
  Widget build(BuildContext context) {
    return const HandwritingOcrPage(
      photos: _NoPhoto(),
      recognizer: _FixedText(),
      corrector: _NoSuggestion(),
    );
  }
}

class _NoPhoto implements PhotoSource {
  const _NoPhoto();

  @override
  Future<String?> takePhoto() async => null;

  @override
  Future<String?> recoverPhoto() async => null;
}

class _FixedText implements PhotoTextRecognizer {
  const _FixedText();

  @override
  Future<String> recognize(String imagePath) async => 'Em là học xinh.';
}

class _NoSuggestion implements SpellingCorrector {
  const _NoSuggestion();

  @override
  Future<List<SpellingSuggestion>> suggest(String text) async => const [];
}
```

**Bước 7. Kiểm tra và chạy**

- `flutter pub get`.
- `flutter analyze`: tiêu chí đạt là **0 lỗi**. Với Flutter 3.50.1, app thử có 9 mức info báo `package:flutter/material.dart` bị đánh dấu deprecated. Đây là thông báo, không phải lỗi. `flutter analyze` mặc định thoát mã 1 khi có info. Dùng `flutter analyze --no-fatal-infos` để thoát mã 0 khi không có lỗi.
- Build debug đã thử: `flutter build apk --debug --split-per-abi --android-skip-build-dependency-validation`. Chạy trên thiết bị: chưa thử.

### Cờ `--dart-define` của OCR

| Cờ | Mặc định | Tác dụng |
| --- | --- | --- |
| `OCR_MAX_LINE_ASPECT` | `16` | Cắt dòng quá rộng tại khoảng trống mực. `0` tắt. Có tác dụng khi dùng `HandwritingOcrDependencies.production()`, vì cờ được đọc bởi `OcrPipelineOptions.fromEnvironment()`. |
| `OCR_DESKEW` | tắt | **Không có tác dụng.** Chống nghiêng chưa nối vào runtime. |
| `OCR_BEAM_WIDTH` | `1` | **Không có tác dụng.** Beam search chưa nối vào runtime. |

Ví dụ: `flutter run --dart-define=OCR_MAX_LINE_ASPECT=0`.

### Dịch sang tiếng Anh

- Công tắc "Dịch sang tiếng Anh" chỉ hiện khi có `translator`. `HandwritingOcrDependencies.production()` truyền `MlKitTextTranslator`. Công tắc mặc định tắt.
- Chiều dịch là tiếng Việt sang tiếng Anh, theo `kTranslationSourceLanguage` và `kTranslationTargetLanguage` trong `lib/features/translation/data/ml_kit_text_translator.dart`. Giả định này chưa được chủ sản phẩm xác nhận.
- Lần dịch đầu tiên tải hai model ML Kit (tiếng Việt và tiếng Anh). Mặc định chỉ tải qua Wi-Fi: tài liệu gói `google_mlkit_translation` ghi `isWifiRequired` mặc định là `true`, chỉ áp dụng trên Android. Kích thước tải chưa kiểm chứng.
- Nếu tự dựng dependencies và không truyền `translator`, màn không có công tắc.

### Giới hạn và rủi ro

- Chưa kiểm chứng trên điện thoại thật. Tốc độ quét trực tiếp chưa đo. Plugin camera chuyển mọi khung hình sang Dart trước khi bộ giới hạn 6 khung/giây bỏ bớt, nên có thể giật.
- Khởi động nguội: mỗi phiên ONNX của OCR có thời gian chờ khởi tạo 20 giây, mỗi lần suy luận 15 giây. Khi quá thời gian hoặc lỗi, OCR chuyển sang ML Kit mà không báo trên màn hình. Chỉ có dòng log `[VietOcr] Falling back due to error`.
- Chính tả AI: khởi tạo 15 giây, suy luận 6 giây. Khi lỗi, app chỉ dùng quy tắc và in `[HybridSpelling] AI fallback activated`.
- Log `[VietOcrMetrics]` được in ở mọi chế độ build, vì `production()` truyền `logOcrMetrics`.
- Model chính tả trong repo này là file 0 byte. Xem bước 3.
- iOS chưa hỗ trợ.
- Bản release chưa kiểm chứng. Xem bước 4.
- Plugin ML Kit dịch thật chưa chạy trên thiết bị.
- `OCR_DESKEW` và `OCR_BEAM_WIDTH` không có tác dụng.

### Không dùng `path:` dependency

Không dùng `path:` dependency để lấy model. Code đọc model bằng đường dẫn `assets/models/...` (`rootBundle` và `createSessionFromAsset` trong `vietocr_onnx_engine.dart` và `onnx_spelling_engine.dart`). Khi gói được dùng qua `path:`, Flutter chỉ đóng gói asset của gói dưới khóa `packages/<tên gói>/assets/...`. Đã kiểm tra bằng `flutter build bundle` trên một app thử: khóa `packages/nhandienchuviettay/assets/...` có, khóa `assets/models/...` không có. Đây là kết quả build bundle, chưa chạy trên thiết bị.
