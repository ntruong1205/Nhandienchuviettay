# OCR chữ viết tay tiếng Việt

Mô-đun Flutter nhận dạng chữ viết tay tiếng Việt trên giấy hoàn toàn offline trên thiết bị, kèm kiểm tra chính tả tiếng Việt theo ngữ cảnh câu, quét trực tiếp qua camera và dịch tùy chọn sang tiếng Anh.

> **Trạng thái kiểm chứng:** Các bước tích hợp dưới đây đã được kiểm tra trên một ứng dụng `flutter create` mới (Android debug, `flutter analyze` 0 lỗi, `flutter build apk --debug`). Tuy nhiên, **chưa kiểm chứng trên điện thoại Android thật** về tốc độ quét trực tiếp, chất lượng nhận diện nét viết tay thực tế và luồng tải model dịch.

## Bạn nhận được gì khi tích hợp

- **Chụp & quét tài liệu**: Giao diện quét tài liệu Google ML Kit (`ScannerMode.base`), tự động dự phòng bằng `image_picker` (hỗ trợ khôi phục ảnh nếu Android tái tạo Activity).
- **Quét trực tiếp (Live OCR)**: Mở camera sau, phát hiện khung hình đứng yên và tự động nhận dạng khi cảnh thay đổi.
- **OCR chữ viết tay tiếng Việt offline**: Tiền xử lý khử lưới ô ly + phát hiện dòng `PP-OCRv4 DBNet` + nhận dạng `VietOCR ONNX FP16`, tự động dự phòng sang `google_mlkit_text_recognition` (`latin`) khi gặp lỗi hoặc quá thời gian.
- **Sửa chính tả tiếng Việt realtime**: Kết hợp mô hình AI `HierarchicalSC` (`ONNX INT8`) và quy tắc cụm từ thuần Dart, gợi ý theo ngữ cảnh câu (ví dụ sửa *"Em là học xinh."* thành *"Em là học sinh."* nhưng giữ *"Bạn ấy rất xinh."*).
- **Dịch tùy chọn trên máy**: Dịch tiếng Việt sang tiếng Anh bằng `google_mlkit_translation` (có thể tắt hoặc bỏ qua nếu không dùng).

## Tài liệu liên quan

- **Bộ tài liệu kiến trúc & công nghệ**:
  - [Tổng quan kiến trúc & quy ước tích hợp](docs/kien-truc.md)
  - [Công nghệ, công cụ & thư viện đang sử dụng (lý do chọn, ưu/nhược điểm)](docs/kien-truc/cong-nghe-va-thu-vien.md)
  - [Nhật ký quyết định thiết kế (ADR)](docs/kien-truc/quyet-dinh-thiet-ke.md)
- **Tài liệu dự án**:
  - [Kế hoạch đồ án](docs/ke-hoach.md) · [Kết quả đo OCR](docs/ocr-improvement/ket-qua.md) · [Hướng dẫn đo máy thật](docs/ocr-improvement/ban-giao-test-may-that.md)
  - [Bảng công việc](coordination/tasks.md) · [Nhật ký bàn giao](coordination/handoffs/HANDOVER.md)

---

## Yêu cầu môi trường & Phạm vi hỗ trợ

| Thành phần | Yêu cầu | Ghi chú |
| --- | --- | --- |
| Flutter & Dart | Flutter `>= 3.47.9`, Dart SDK `^3.13.7` | Đã thử tích hợp trên Flutter 3.50.1 (`sdk: ^3.14.0`). |
| Android | `minSdk >= 23` (khuyến nghị `24`), JDK `>= 17`, Android SDK 36, NDK đầy đủ | Plugin `camera` yêu cầu `minSdk` tối thiểu 23. |
| Python (tùy chọn) | Python `>= 3.10` | Dùng để chạy script tải model OCR hoặc export model chính tả. |
| iOS | **Chưa hỗ trợ** | Repo không có thư mục `ios/` và chưa thử build/chạy trên iOS. |
| Hình thức tích hợp | **Sao chép mã nguồn** | Không dùng `path:` dependency (xem [lý do ở Bước 8](#không-dùng-path-dependency)). |

---

## Tích hợp vào dự án khác

Làm theo lần lượt 8 bước dưới đây để đưa toàn bộ màn hình `HandwritingOcrPage` (hoặc từng dịch vụ OCR / chính tả riêng lẻ) vào một ứng dụng Flutter Android có sẵn.

### Bước 1: Sao chép mã nguồn vào `lib/` của dự án đích

Sao chép các thành phần sau từ thư mục `lib/` của repo này vào đúng đường dẫn tương ứng trong `lib/` của ứng dụng bạn:

- `lib/handwriting_ocr.dart` *(file barrel công khai — điểm import duy nhất)*
- `lib/app/` *(toàn bộ thư mục: màn hình, theme, controller chỉnh sửa và widgets)*
- `lib/features/recognition/` *(tiền xử lý ảnh, DBNet + VietOCR ONNX, ML Kit fallback, nguồn ảnh)*
- `lib/features/spelling/` *(tokenizer UTF-16, engine ONNX chính tả, quy tắc cụm từ, controller)*
- `lib/features/live_ocr/` *(phát hiện khung đứng yên, camera live source, màn hình quét trực tiếp)*
- `lib/features/translation/` *(dịch trên máy tùy chọn qua ML Kit)*

> **Không cần sao chép:** `lib/main.dart`, `test/`, `integration_test/`. File `lib/features/recognition/data/vietocr_beam_search.dart` hiện không được file nào trong `lib/` import (chỉ dùng trong `test/`), bạn có thể bỏ qua nếu muốn.

Ví dụ lệnh sao chép nhanh (thay `<SOURCE_REPO>` và `<TARGET_APP>` bằng đường dẫn thực tế):

**PowerShell (Windows):**

```powershell
$src = "<SOURCE_REPO>\lib"
$dst = "<TARGET_APP>\lib"
Copy-Item "$src\handwriting_ocr.dart" "$dst\handwriting_ocr.dart" -Force
Copy-Item "$src\app" "$dst\app" -Recurse -Force
New-Item -ItemType Directory -Force -Path "$dst\features" | Out-Null
foreach ($mod in @("recognition", "spelling", "live_ocr", "translation")) {
  Copy-Item "$src\features\$mod" "$dst\features\$mod" -Recurse -Force
}
```

**Bash (macOS/Linux):**

```bash
SRC="<SOURCE_REPO>/lib"
DST="<TARGET_APP>/lib"
cp "$SRC/handwriting_ocr.dart" "$DST/handwriting_ocr.dart"
cp -R "$SRC/app" "$DST/app"
mkdir -p "$DST/features"
for mod in recognition spelling live_ocr translation; do
  cp -R "$SRC/features/$mod" "$DST/features/$mod"
done
```

---

### Bước 2: Thêm dependencies vào `pubspec.yaml`

Mở `pubspec.yaml` của dự án đích và thêm các thư viện sau vào mục `dependencies:` (khớp phiên bản đã kiểm chứng trong repo này):

```yaml
dependencies:
  flutter:
    sdk: flutter
  camera: ^0.12.2
  flutter_onnxruntime: ^1.10.0
  google_mlkit_document_scanner: ^0.7.2
  google_mlkit_text_recognition: ^1.0.3
  google_mlkit_translation: ^1.0.3
  image: ^4.3.0
  image_picker: ^1.2.4
  unorm_dart: ^0.3.4
```

Vai trò ngắn gọn từng gói:
- `camera`: Lấy luồng hình ảnh YUV420 và chụp ảnh cho chế độ quét trực tiếp.
- `flutter_onnxruntime`: Chạy suy luận offline 3 model OCR và 1 model sửa chính tả.
- `google_mlkit_document_scanner`: Mở giao diện quét giấy (`ScannerMode.base`).
- `google_mlkit_text_recognition`: OCR dự phòng (Latin) khi pipeline VietOCR lỗi hoặc quá thời gian.
- `google_mlkit_translation`: Dịch văn bản Việt → Anh trên thiết bị (có thể bỏ nếu xóa hẳn phần dịch, nhưng nếu giữ nguyên `lib/handwriting_ocr.dart` thì bắt buộc phải khai báo).
- `image`: Giải mã ảnh JPEG/PNG, xử lý hướng EXIF trong tiền xử lý ảnh.
- `image_picker`: Nguồn chụp dự phòng và khôi phục ảnh qua `retrieveLostData()` khi Android thu hồi Activity.
- `unorm_dart`: Chuẩn hóa Unicode NFC khi tách token tiếng Việt cho mô hình chính tả.

Sau đó chạy:

```bash
flutter pub get
```

---

### Bước 3: Chuẩn bị model AI và khai báo assets

Mã nguồn nạp model bằng đường dẫn cố định từ gốc bundle (`assets/models/...`), vì vậy bạn phải đặt **đúng 7 file** sau vào thư mục `assets/models/` của dự án đích:

| Đường dẫn bắt buộc trong dự án đích | Dung lượng tham khảo | Nguồn lấy |
| --- | --- | --- |
| `assets/models/ocr/ch_PP-OCRv4_det_infer.onnx` | ~4.75 MB | Tải qua `tools/setup_ocr_models.py` |
| `assets/models/ocr/vietocr_encoder_fp16.onnx` | ~56.7 MB (v2) / ~56.8 MB (baseline) | Chép từ bản v2 hoặc tải baseline |
| `assets/models/ocr/vietocr_decoder_fp16.onnx` | ~19.8 MB (v2) / ~20.2 MB (baseline) | Chép từ bản v2 hoặc tải baseline |
| `assets/models/ocr/vietocr_vocab.txt` | 233 dòng (~701–933 byte) | Có sẵn trong git của repo này |
| `assets/models/word_vocab.json` | ~279 KB | Có sẵn trong git của repo này |
| `assets/models/char_vocab.json` | ~2.5 KB | Có sẵn trong git của repo này |
| `assets/models/spelling_best_int8.onnx` | ~30.6 MB | Export bằng `tools/export_spelling_onnx.py` hoặc nhận từ chủ dự án |

#### Cách lấy đầy đủ các file model

1. **Ba file từ điển (`vietocr_vocab.txt`, `word_vocab.json`, `char_vocab.json`)**: Chép trực tiếp từ `assets/models/` của repo này sang `assets/models/` của dự án đích.
2. **Ba file `.onnx` của OCR (`ch_PP-OCRv4_det_infer.onnx`, `vietocr_encoder_fp16.onnx`, `vietocr_decoder_fp16.onnx`)**:
   - Nếu bạn có thư mục `vietocr_htr_v2/export/` cục bộ: chạy từ repo gốc:
     ```bash
     python tools/setup_ocr_models.py
     ```
   - Nếu là bản clone mới không có `vietocr_htr_v2/export/`: chạy với `--source baseline` để tải từ HuggingFace (~82 MB):
     ```bash
     python tools/setup_ocr_models.py --source baseline
     ```
   - **Lưu ý trên Windows (CRLF):** Script đối chiếu `vietocr_vocab.txt` với kích thước 701 byte (LF), còn bản checkout trên Windows là 933 byte (CRLF) nên script có thể ghi đè file này. Sau khi chạy script ở repo gốc, khôi phục lại file theo git trước khi chép sang app đích:
     ```bash
     git checkout -- assets/models/ocr/vietocr_vocab.txt
     ```
3. **File `assets/models/spelling_best_int8.onnx` (~30.6 MB)**:
   - File này nằm trong `.gitignore` nên không có sẵn trong git khi clone mới.
   - Nếu bạn có repo `vietnamese_spell_correction` và checkpoint `best_327000.pt`, chạy:
     ```bash
     python tools/export_spelling_onnx.py
     ```
   - Nếu không có model thật nhưng muốn build trước để thử giao diện/OCR: tạo một file **0 byte** đúng tại `assets/models/spelling_best_int8.onnx` (nếu thiếu file này hoàn toàn, `flutter build` sẽ báo lỗi `No file or variants found for asset`). Khi dùng file 0 byte:
     - Ứng dụng vẫn hoạt động với bộ sửa chính tả theo quy tắc Dart (`VietnameseSpellingCorrector`).
     - Lần kiểm tra chính tả đầu tiên sẽ đợi lần nạp ONNX lỗi xong (tối đa `aiTimeout` 20 giây mặc định) rồi tự chuyển `isAiAvailable` sang `false` cho các lần sau.

#### Khai báo vào `pubspec.yaml` của dự án đích

```yaml
flutter:
  uses-material-design: true
  assets:
    - assets/models/spelling_best_int8.onnx
    - assets/models/word_vocab.json
    - assets/models/char_vocab.json
    - assets/models/ocr/ch_PP-OCRv4_det_infer.onnx
    - assets/models/ocr/vietocr_encoder_fp16.onnx
    - assets/models/ocr/vietocr_decoder_fp16.onnx
    - assets/models/ocr/vietocr_vocab.txt
```

---

### Bước 4: Cấu hình Android

#### 4.1. Quyền camera trong `android/app/src/main/AndroidManifest.xml`

Thêm quyền sau vào trước thẻ `<application>`:

```xml
<uses-permission android:name="android.permission.CAMERA"/>
```

> **Lưu ý về quyền tự động gộp:**
> - Plugin `camera` (`camera_android_camerax`) tự gộp thêm `RECORD_AUDIO` và `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion=28`) vào manifest build. Ứng dụng này khởi tạo `CameraController(..., enableAudio: false)` nên không ghi âm, nhưng nếu đưa lên Google Play bạn cần cân nhắc thêm `tools:node="remove"` cho `RECORD_AUDIO` (chưa thử nghiệm).
> - Thư viện `google_mlkit_translation` tự gộp `INTERNET` và `ACCESS_NETWORK_STATE` để tải mô hình dịch ở lần đầu.

#### 4.2. `android/app/build.gradle.kts`

Kiểm tra các thiết lập tối thiểu sau:

- `compileOptions` & `kotlin.compilerOptions`: dùng Java/JVM 17 (`JavaVersion.VERSION_17`, `JvmTarget.JVM_17`).
- `minSdk`: phải **từ 23 trở lên** (khuyến nghị `24`), ví dụ:
  ```kotlin
  minSdk = maxOf(flutter.minSdkVersion, 24)
  ```
- **Nếu bật minify / R8 cho bản `release`:** tạo file `android/app/proguard-rules.pro` với nội dung:
  ```proguard
  # Giữ lớp Java/JNI của ONNX Runtime cho flutter_onnxruntime
  -keep class ai.onnxruntime.** { *; }

  # Tắt cảnh báo R8 cho các script tùy chọn của ML Kit không đóng gói (CJK/Devanagari)
  -dontwarn com.google.mlkit.vision.text.**
  ```
  Và khai báo trong `buildTypes.release` của `android/app/build.gradle.kts`:
  ```kotlin
  buildTypes {
      release {
          proguardFiles(
              getDefaultProguardFile("proguard-android-optimize.txt"),
              "proguard-rules.pro",
          )
      }
  }
  ```
  *(Cảnh báo: bản `release` trên app tích hợp mới chưa được kiểm chứng end-to-end.)*

#### 4.3. Lưu ý phiên bản Android Gradle Plugin (AGP)

Nếu Flutter SDK của bạn báo lỗi không tương thích AGP khi build (ví dụ app mới tạo dùng AGP mới hơn hoặc thấp hơn kiểm tra của Flutter), có thể kiểm tra bằng cờ `--android-skip-build-dependency-validation` khi chạy `flutter build`, hoặc nâng/điều chỉnh phiên bản AGP trong `android/settings.gradle.kts` của dự án đích cho khớp yêu cầu Flutter SDK.

---

### Bước 5: Nhúng màn hình hoặc dịch vụ vào code Flutter

Import duy nhất qua file barrel:

```dart
import 'package:<ten_app_cua_ban>/handwriting_ocr.dart';
```

> **Quan trọng về cây Widget:** `HandwritingOcrPage` tự dựng `Scaffold` nhưng **không** tự tạo `MaterialApp`. Bạn phải đặt nó bên trong `MaterialApp` (hoặc dưới widget cung cấp `Theme` và `ScaffoldMessenger`, vì thao tác sao chép văn bản gọi `ScaffoldMessenger.of(context)`).

#### Cách A — Nhúng toàn bộ màn hình OCR (Khuyên dùng)

Khởi tạo `HandwritingOcrDependencies.production()` **một lần trong `State`** (tránh tạo lại trong `build()` để không nạp lại phiên ONNX mỗi lần render):

```dart
import 'package:flutter/material.dart';
import 'package:<ten_app_cua_ban>/handwriting_ocr.dart';

void main() => runApp(const MaterialApp(home: HomeEntryPage()));

class HomeEntryPage extends StatelessWidget {
  const HomeEntryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ứng dụng của tôi')),
      body: Center(
        child: FilledButton(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const OcrRoute()),
            );
          },
          child: const Text('Mở OCR chữ viết tay'),
        ),
      ),
    );
  }
}

class OcrRoute extends StatefulWidget {
  const OcrRoute({super.key});

  @override
  State<OcrRoute> createState() => _OcrRouteState();
}

class _OcrRouteState extends State<OcrRoute> {
  final _deps = HandwritingOcrDependencies.production();

  @override
  Widget build(BuildContext context) {
    return HandwritingOcrPage(
      photos: _deps.photos,
      recognizer: _deps.recognizer,
      corrector: _deps.corrector,
      translator: _deps.translator, // Truyền null nếu muốn ẩn công tắc dịch
    );
  }
}
```

#### Cách B — Tắt tính năng dịch hoặc tùy biến theme

- **Ẩn công tắc "Dịch sang tiếng Anh"**: truyền `translator: null` vào `HandwritingOcrPage`.
- **Tùy biến bảng màu chính tả**: `HandwritingOcrPage` dùng `SpellingThemeColors.of(context)` (mặc định tự rơi về `SpellingThemeColors.light`). Nếu muốn đổi màu gạch chân lỗi hoặc màu nền cảnh báo theo brand của app bạn, hãy import `package:<ten_app_cua_ban>/app/theme/app_theme.dart` và thêm `SpellingThemeColors(...)` vào `ThemeData.extensions`.
- **Chỉ dùng API nhận dạng / chính tả (không dùng UI có sẵn)**: bạn có thể gọi trực tiếp `final deps = HandwritingOcrDependencies.production();`, sau đó dùng `await deps.recognizer.recognize(imagePath)` và `await deps.corrector.suggest(text)`. Lưu ý bọc `deps.recognizer` bằng `SerializedPhotoTextRecognizer(deps.recognizer)` nếu có nhiều nguồn gọi nhận dạng cùng lúc.

#### Cách C — Dùng dependencies giả để test UI / Preview nhanh

```dart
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

> **Dọn test mặc định nếu tạo app mới:** `flutter create` sinh sẵn `test/widget_test.dart` tham chiếu `MyApp`. Hãy xóa hoặc cập nhật file này để `flutter analyze` không báo lỗi.

---

### Bước 6: Tùy chọn runtime (`--dart-define`) & Cấu hình dịch

#### Cờ `--dart-define` cho OCR

Có hiệu lực khi dùng `HandwritingOcrDependencies.production()` (đọc qua `OcrPipelineOptions.fromEnvironment()`):

| Cờ | Mặc định | Tác dụng thực tế |
| --- | --- | --- |
| `OCR_MAX_LINE_ASPECT` | `16` | Tự cắt các hộp dòng quá rộng tại khoảng trống mực (`width / height > 16`). Đặt `0` để tắt. |
| `OCR_DESKEW` | `false` | **Chưa có tác dụng.** Thuật toán chống nghiêng chưa đạt cổng đo nên chưa nối vào runtime. |
| `OCR_BEAM_WIDTH` | `1` | **Chưa có tác dụng.** Beam search chưa nối vào runtime (mặc định luôn dùng greedy). |

Ví dụ tắt cắt dòng dài khi chạy:

```bash
flutter run --dart-define=OCR_MAX_LINE_ASPECT=0
```

#### Cấu hình dịch trên thiết bị

- Mặc định dịch từ **tiếng Việt (`vi`) sang tiếng Anh (`en`)**, định nghĩa tại `kTranslationSourceLanguage` và `kTranslationTargetLanguage` trong `lib/features/translation/data/ml_kit_text_translator.dart`.
- Lần đầu bật công tắc dịch, `google_mlkit_translation` tải model của hai ngôn ngữ trên về máy. Theo mặc định của plugin trên Android, `isWifiRequired = true` nên cần kết nối Wi-Fi ở lần tải đầu tiên; các lần sau chạy offline.

---

### Bước 7: Kiểm tra, build và theo dõi log

Chạy các lệnh kiểm tra trong thư mục gốc của dự án đích:

```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter build apk --debug --split-per-abi
flutter run
```

*(Với Flutter 3.50.1, `flutter analyze` có thể xuất hiện một số cảnh báo mức `info` dạng `deprecated_member_use` — tiêu chí đạt là **0 lỗi**.)*

Khi chạy thử trên thiết bị/emulator, bạn có thể theo dõi các log chẩn đoán sau trong `logcat` / console:
- `[VietOcrMetrics]`: Thống kê thời gian từng bước (`preprocess`, `detect`, `boxExtract`, `encode`, `decode`, `total`, `lines`, `steps`) — in ở mọi chế độ build.
- `[VietOcr] Falling back due to error`: Pipeline VietOCR ONNX gặp lỗi hoặc quá timeout (init 20s / infer 15s) và đã tự chuyển sang ML Kit Latin.
- `[HybridSpelling] AI fallback activated`: Model ONNX chính tả lỗi hoặc quá timeout (init 15s / infer 6s / hybrid 20s) và đã chuyển sang chỉ dùng quy tắc cụm từ Dart.

---

### Bước 8: Khắc phục sự cố & Giới hạn đã biết

#### Khắc phục sự cố thường gặp

| Triệu chứng / Lỗi | Nguyên nhân | Cách xử lý |
| --- | --- | --- |
| `No file or variants found for asset: assets/models/spelling_best_int8.onnx` | Thiếu file model chính tả trong `assets/models/` | Export bằng `tools/export_spelling_onnx.py` hoặc tạo file 0 byte tạm nếu chỉ test quy tắc Dart. |
| Build thành công nhưng runtime không tìm thấy `assets/models/...` | Tích hợp bằng `path:` dependency khiến Flutter đóng gói dưới `packages/<pkg>/assets/...` | Sao chép mã nguồn và assets trực tiếp theo Bước 1–3. |
| `setup_ocr_models.py` ghi đè `vietocr_vocab.txt` trên Windows | Git Windows checkout CRLF (933 byte) khác 701 byte (LF) | Chạy `git checkout -- assets/models/ocr/vietocr_vocab.txt` sau khi chạy script. |
| Lỗi kiểm tra phiên bản AGP khi chạy `flutter build` | Phiên bản AGP trong dự án không khớp ngưỡng kiểm tra của Flutter SDK | Nâng AGP trong `settings.gradle.kts` hoặc thêm `--android-skip-build-dependency-validation` khi chẩn đoán. |
| R8/Minify lỗi hoặc crash ONNX ở bản `release` | Thiếu rule ProGuard giữ JNI binding của ONNX Runtime | Thêm `proguard-rules.pro` như Bước 4.2. |
| Quét trực tiếp tự rơi về ML Kit ở lần đầu | Khởi động nguội 3 phiên ONNX trên máy yếu vượt `sessionInitTimeout = 20s` | Tăng `sessionInitTimeout` trong `FlutterVietOcrOnnxRuntime` hoặc khởi tạo trước khi người dùng quét. |

#### Không dùng `path:` dependency

Không nhúng repo này như một package qua `path:` trong `pubspec.yaml` để lấy model có sẵn. Lý do: `vietocr_onnx_engine.dart` và `onnx_spelling_engine.dart` đọc trực tiếp đường dẫn gốc `assets/models/...` qua `rootBundle` và `createSessionFromAsset`. Khi khai báo qua `path:`, Flutter đóng gói asset dưới tiền tố `packages/nhandienchuviettay/assets/...` và không có khóa `assets/models/...` ở gốc bundle (đã kiểm chứng bằng `flutter build bundle`).

#### Giới hạn hiện tại

1. **Chưa kiểm chứng trên điện thoại Android thật**: Độ chính xác nhận diện chữ viết tay thực tế, tốc độ camera quét trực tiếp (`CameraLiveSource` chuyển khung hình sang Dart trước khi bộ giới hạn 6 fps bỏ bớt nên có thể gây giật trên máy cấu hình thấp) và luồng tải model dịch khi mất mạng chưa được đo trên thiết bị vật lý.
2. **Hủy quét trực tiếp**: Khi thoát `LiveScanPage`, lần nhận dạng đang chạy không bị hủy giữa chừng mà chạy nốt ở nền (kết quả bị bỏ qua); lần chụp/quét kế tiếp sẽ phải đợi nó hoàn tất qua `SerializedPhotoTextRecognizer`.
3. **Bản `release` và iOS**: Bản `release` trên app tích hợp mới chưa được test chạy thực tế; iOS chưa được hỗ trợ.

---

## Chạy trực tiếp repo này (Chế độ phát triển)

Nếu bạn clone repo này để phát triển hoặc chạy test độc lập (không tích hợp vào app khác):

```bash
flutter doctor
flutter pub get
# Nạp bộ model OCR chữ viết tay vào assets/models/ocr/
python tools/setup_ocr_models.py          # hoặc thêm --source baseline nếu chưa có vietocr_htr_v2/export/
# Tạo model chính tả ONNX INT8 (cần repo vietnamese_spell_correction + checkpoint)
python tools/export_spelling_onnx.py
flutter run
```

Kiểm tra chất lượng mã nguồn:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```
