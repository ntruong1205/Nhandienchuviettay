# Camera trực tiếp, dịch và gói tích hợp (OCR-08) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Thêm màn camera quét trực tiếp (đọc chữ viết tay rồi hiện kết quả và bản dịch ngay trên khung camera), một nút camera cho chọn "Quét trực tiếp" hoặc "Chụp ảnh", và bộ hướng dẫn trong README để dự án khác gắn tính năng này vào.

**Architecture:** Luồng chụp ảnh hiện có (`PhotoSource` → `PhotoTextRecognizer.recognize(path)` → sửa chính tả) giữ nguyên. Chế độ trực tiếp thêm `LiveOcrController` (thuần Dart, kiểm thử được bằng camera giả): nhận khung hình nhỏ để phát hiện máy đang đứng yên, và khi đứng yên thì chụp một ảnh tĩnh qua `LiveCameraSource.capture()` rồi chạy đúng `PhotoTextRecognizer` hiện có, mỗi lần chỉ một việc đang chạy. Dịch là một lớp riêng (`TextTranslator`) bật tắt được. Phần tích hợp tách `HandwritingOcrPage` thành widget công khai không kèm `MaterialApp`.

**Tech Stack:** Flutter 3.50.1 / Dart, `camera` (mới), `google_mlkit_translation` (mới, dịch trên máy), `flutter_onnxruntime`, `google_mlkit_text_recognition`, `google_mlkit_document_scanner` (đã có).

**Spec:** không có file thiết kế riêng. Các ý tưởng của người dùng ngày 2026-12-09 nằm ở mục "Mục tiêu và giả định" dưới đây; plan là nguồn quyết định.

## Mục tiêu và giả định

Người dùng yêu cầu: (1) nhận diện realtime, chĩa camera vào là quét và dịch ngay trên camera; (2) bộ tài liệu hướng dẫn người khác tích hợp dự án vào dự án của họ, tạm để trong README; (3) nút camera cho chọn dịch realtime hoặc chụp, chế độ chụp nhận diện như màn Google Lens mà người dùng gửi (ảnh chụp, dòng chữ đọc được hiện bên dưới).

Giả định do plan tự đặt, **người dùng chưa xác nhận** (câu hỏi về ngôn ngữ dịch chưa được trả lời):
- A1. "Dịch" = tiếng Việt → tiếng Anh, chạy trên máy bằng ML Kit, bật tắt được. Mô hình dịch (khoảng 30 MB) tải lần đầu khi có mạng. Nếu người dùng muốn ngôn ngữ khác thì chỉ đổi một hằng số ở Task 6.
- A2. "Realtime" = quét liên tục khi máy đứng yên, không phải đọc từng khung hình 30 fps. VietOCR đo được ~1,2 s/dòng trên desktop và 9–25 s/ảnh trên emulator; tốc độ trên điện thoại thật chưa đo.
- A3. Kết quả trực tiếp hiện thành khung chữ ở cạnh dưới màn camera (chưa vẽ chữ chồng lên từng dòng trên ảnh, vì `recognize` chỉ trả `String`, không trả toạ độ hộp). Vẽ chồng từng dòng là việc sau.
- A4. Chế độ chụp giữ luồng hiện có (chụp bằng trình quét tài liệu, sửa chính tả trong ô nhập) và chỉ thêm ảnh thu nhỏ và dòng dịch.

## Global Constraints

- Mặc định bản sản phẩm vẫn là `OcrPipelineOptions` hiện tại; không đổi pipeline OCR, không đổi chữ ký `PhotoTextRecognizer` và `PhotoSource` (đây là kiểu dùng chung, đọc `docs/kien-truc.md`; thêm kiểu mới, không sửa kiểu cũ).
- Mọi chuỗi giao diện bằng tiếng Việt có dấu; mã định danh bằng tiếng Anh.
- Kiểm tra: `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze --no-pub` (cơ sở: 16 cảnh báo `deprecated_member_use` đã có, không thêm), `flutter test --no-pub`.
- Chưa thể kiểm chứng trên điện thoại thật ở máy này (chỉ có emulator, camera ảo). Mọi tài liệu phải ghi "Chưa kiểm chứng trên điện thoại thật" cho phần camera và tốc độ.
- Không push và không merge vào `develop` khi chưa được người dùng đồng ý. Nhánh: `feat/ocr-08-camera-truc-tiep` cắt từ `develop`. Mã việc `OCR-08` ghi trong commit; thêm dòng OCR-08 vào `coordination/tasks.md` và một dòng vào `coordination/handoffs/HANDOVER.md` khi kết thúc (AGENTS.md).
- Mô hình ONNX không commit.

## Review Focus

1. Người dùng từ chối quyền camera, hoặc máy không có camera: màn trực tiếp hiện thông báo và nút quay lại, không văng lỗi (Task 3).
2. Rời màn hoặc đưa app xuống nền khi đang quét: camera và luồng khung hình được giải phóng, không còn OCR chạy ngầm (Task 3).
3. OCR chậm hơn khoảng nghỉ giữa các lần quét: chỉ một lần chạy cùng lúc, không xếp hàng chồng chất (Task 2).
4. Cảnh trống hoặc ảnh mờ làm `recognize` trả `''` hoặc ném lỗi: giữ kết quả tốt trước đó, không xoá thành rỗng (Task 2). Việc OCR lặng lẽ chuyển sang ML Kit bên trong `recognize` không nhìn thấy được từ màn này; người test theo dõi dòng log `[VietOcr] Falling back due to error` như đã ghi trong tài liệu bàn giao (Task 8).
5. Máy đứng yên trên cùng một cảnh lâu: không quét lại liên tục gây nóng máy và hao pin; tự tạm dừng sau 30 giây không đổi cảnh (Task 2).
6. Dịch khi chưa có mô hình và không có mạng: hiện thông báo "cần mạng lần đầu", văn bản gốc vẫn hiện (Task 6).

---

### Task 1: Tách widget tích hợp và cửa vào công khai

**Files:**
- Modify: `lib/app/handwriting_app.dart` (đổi `_OcrPage` thành `HandwritingOcrPage` công khai, `HandwritingApp` dùng nó), `lib/main.dart` (chuyển phần dựng phụ thuộc ra hàm công khai)
- Create: `lib/handwriting_ocr.dart` (file barrel xuất các kiểu cần để tích hợp), `lib/app/handwriting_ocr_dependencies.dart`
- Test: `test/handwriting_ocr_embedding_test.dart`
- Modify: `coordination/tasks.md` (thêm dòng OCR-08, trạng thái "Đang làm")

**Interfaces:**
- Produces: `class HandwritingOcrPage extends StatefulWidget { const HandwritingOcrPage({required PhotoSource photos, required PhotoTextRecognizer recognizer, required SpellingCorrector corrector, super.key}); }` — không bọc `MaterialApp`, dùng được trong `Navigator`/`Scaffold` của dự án khác.
- Produces: `final class HandwritingOcrDependencies { const HandwritingOcrDependencies({required this.photos, required this.recognizer, required this.corrector}); factory HandwritingOcrDependencies.production({OcrPipelineOptions? options}); }` — dựng đúng bộ phụ thuộc đang nằm trong `main()` (`DocumentScannerPhotoSource`, `buildVietOcrRecognizer`, `HybridOfflineSpellingCorrector`). `main()` gọi `.production()` rồi truyền vào `HandwritingApp`. Giữ nguyên `buildVietOcrRecognizer` và cờ `OCR_*`.
- `lib/handwriting_ocr.dart` xuất: `HandwritingOcrPage`, `HandwritingOcrDependencies`, `PhotoSource`, `PhotoTextRecognizer`, `SpellingCorrector`, `OcrPipelineOptions`, `VietOcrPhotoTextRecognizer`, `MlKitPhotoTextRecognizer`.

- [ ] **Step 1: Test lỗi** `test/handwriting_ocr_embedding_test.dart`: (a) `HandwritingOcrPage` dựng được bên trong một `MaterialApp` do test tự tạo (không phải `HandwritingApp`) với các đối tượng giả và hiện chữ "Chụp ảnh chữ viết tay"; (b) `HandwritingOcrDependencies` dựng được với đối tượng giả mà không chạm ONNX; (c) `package:nhandienchuviettay/handwriting_ocr.dart` nhập được và `HandwritingOcrPage` có sẵn.
- [ ] **Step 2: Chạy, mong đợi FAIL**: `flutter test --no-pub test/handwriting_ocr_embedding_test.dart` (lỗi không có `HandwritingOcrPage`).
- [ ] **Step 3: Cài đặt** theo mục Interfaces. Hành vi của `_OcrPage` không đổi; chỉ đổi tên, mở công khai, và chuyển phần dựng phụ thuộc. Chạy lại cả `test/main_wiring_test.dart` và `test/widget_test.dart`, mong đợi vẫn PASS (nếu `main_wiring_test.dart` kiểm tra chuỗi nguồn của `main.dart`, cập nhật cho khớp chỗ dựng mới nhưng giữ nguyên ý: có truyền `onMetrics` và `OcrPipelineOptions.fromEnvironment()`).
- [ ] **Step 4: Kiểm tra** `flutter test --no-pub`, `dart format`, `flutter analyze --no-pub` (16 cảnh báo cơ sở).
- [ ] **Step 5: Commit** `refactor(ocr): expose embeddable HandwritingOcrPage and dependencies [OCR-08]`.

---

### Task 2: Logic quét trực tiếp thuần Dart

**Files:**
- Create: `lib/features/live_ocr/domain/live_camera_source.dart`, `lib/features/live_ocr/application/frame_stability_detector.dart`, `lib/features/live_ocr/application/live_ocr_controller.dart`
- Test: `test/features/live_ocr/frame_stability_detector_test.dart`, `test/features/live_ocr/live_ocr_controller_test.dart`

**Interfaces:**
- Produces: `final class LumaFrame { const LumaFrame(this.luma); final Uint8List luma; /* 32×32 = 1024 byte, điểm sáng 0–255 */ }`
- Produces: `abstract interface class LiveCameraSource { Stream<LumaFrame> get frames; Future<String> capture(); Future<void> dispose(); }` — `frames` phát tối đa ~6 khung hình/giây; `capture()` trả đường dẫn ảnh tĩnh.
- Produces: `final class FrameStabilityDetector { FrameStabilityDetector({double stableThreshold = 6.0, int requiredStableFrames = 3, double changedThreshold = 12.0}); void addFrame(LumaFrame f); bool get isStable; bool get changedSinceCapture; void markCaptured(); }` — "độ chênh" = trung bình trị tuyệt đối hiệu từng điểm giữa hai khung liên tiếp (isStable khi đủ `requiredStableFrames` chênh liên tiếp dưới `stableThreshold`); `changedSinceCapture` so khung hiện tại với khung lúc `markCaptured()` gần nhất, vượt `changedThreshold` thì true; trước lần `markCaptured()` đầu tiên là true.
- Produces: `static Uint8List downsampleLuma(Uint8List yPlane, int width, int height, int rowStride)` trong cùng file, trả 1024 byte (lấy trung bình theo ô).
- Produces: `enum LiveOcrStatus { starting, waitingForStillCamera, reading, showing, paused, error }`; `final class LiveOcrController extends ChangeNotifier { LiveOcrController({required LiveCameraSource camera, required PhotoTextRecognizer recognizer, Duration minInterval = const Duration(milliseconds: 1500), Duration idlePause = const Duration(seconds: 30), DateTime Function() now = DateTime.now}); LiveOcrStatus get status; String get text; Object? get error; void start(); void resume(); Future<void> disposeController(); }`. Controller chỉ biết `recognize` trả chuỗi hay ném lỗi (không phân biệt được khi OCR tự chuyển sang ML Kit bên trong): lỗi đặt `status = error` kèm `error` và giữ nguyên `text` cũ.

- [ ] **Step 1: Test lỗi cho bộ phát hiện đứng yên**: hai khung giống nhau liên tiếp ×3 → `isStable`; một khung khác nhiều (độ chênh > ngưỡng) đặt lại bộ đếm; `changedSinceCapture` true trước `markCaptured()`, false sau khi markCaptured với khung giống, true khi cảnh đổi quá `changedThreshold`; `downsampleLuma` trên ảnh 64×64 toàn 100 trả 1024 byte toàn 100 và xử lý `rowStride > width`.
- [ ] **Step 2: Test lỗi cho controller** bằng `LiveCameraSource` giả và `PhotoTextRecognizer` giả có thể trễ theo ý: (a) máy đứng yên và cảnh đã đổi → gọi `capture()` đúng một lần rồi `recognize(path)` đúng một lần, `status` đi `waitingForStillCamera` → `reading` → `showing`, `text` là kết quả; (b) khi `recognize` đang chạy mà có thêm khung đứng yên và cảnh đổi → không gọi `capture` lần hai (một lần chạy cùng lúc, không xếp hàng); (c) hai lần quét cách nhau dưới `minInterval` (đồng hồ giả) → lần sau bị hoãn; (d) kết quả `''` không ghi đè `text` đang có; (e) `recognize` ném lỗi → `status == error`, `text` giữ nguyên, controller vẫn quét lại được sau `resume()`; (f) không đổi cảnh trong `idlePause` → `status == paused` và không gọi `capture` nữa cho tới khi cảnh đổi hoặc `resume()`; (g) `disposeController()` huỷ đăng ký luồng khung hình, gọi `camera.dispose()` một lần, và không `notifyListeners` sau đó.
- [ ] **Step 3: Chạy, mong đợi FAIL.**
- [ ] **Step 4: Cài đặt** theo Interfaces; controller dùng cờ một-lần-chạy, không dùng hàng đợi.
- [ ] **Step 5: Chạy `flutter test --no-pub test/features/live_ocr`, mong đợi PASS; `dart format`, `flutter analyze --no-pub`.**
- [ ] **Step 6: Commit** `feat(live-ocr): add stable-frame detector and single-flight live controller [OCR-08]`.

---

### Task 3: Màn camera trực tiếp

**Files:**
- Modify: `pubspec.yaml` (thêm `camera` bằng `flutter pub add camera --no-pub` rồi `flutter pub get`), `android/app/src/main/AndroidManifest.xml` (quyền `android.permission.CAMERA` nếu chưa có), `android/app/build.gradle.kts` (chỉ tăng `minSdk` nếu `flutter pub get`/build báo thư viện camera yêu cầu cao hơn 21; ghi lý do vào `docs/ocr-improvement/ket-qua.md` mục mới `## Camera trực tiếp`)
- Create: `lib/features/live_ocr/data/camera_live_source.dart`, `lib/features/live_ocr/presentation/live_scan_page.dart`
- Test: `test/features/live_ocr/live_scan_page_test.dart`

**Interfaces:**
- Consumes: `LiveCameraSource`, `LiveOcrController`, `LiveOcrStatus` (Task 2); `PhotoTextRecognizer`.
- Produces: `final class CameraLiveSource implements LiveCameraSource` dựng trên `CameraController` (camera sau, độ phân giải trung bình, `ImageFormatGroup.yuv420`): `startImageStream` lấy mặt phẳng Y rồi `FrameStabilityDetector.downsampleLuma`, giới hạn ~6 khung/giây; `capture()` dùng `takePicture()` (nếu ảnh tĩnh không chụp được khi đang có luồng ảnh thì dừng luồng, chụp, rồi bật lại luồng); `dispose()` dừng luồng và `CameraController.dispose()`.
- Produces: `Future<String?> showLiveScanPage(BuildContext context, {required PhotoTextRecognizer recognizer, LiveCameraSource Function()? cameraFactory})` đẩy `LiveScanPage` và trả văn bản người dùng chọn "Dùng văn bản này", hoặc `null` khi quay lại. `cameraFactory` mặc định dựng `CameraLiveSource`; test truyền nguồn giả.
- `LiveScanPage` hiện xem trước camera, khung kết quả cạnh dưới (văn bản đọc được, nhãn trạng thái: "Giữ yên máy để quét", "Đang đọc…", "Đã tạm dừng, chạm để quét tiếp", "Không đọc được lần này"), nút "Dùng văn bản này" (bật khi `text` không rỗng), nút quay lại. Khi quyền camera bị từ chối hoặc không có camera: hiện thông báo tiếng Việt kèm nút quay lại. Gắn `WidgetsBindingObserver` để tạm dừng/giải phóng camera khi app xuống nền và khôi phục khi quay lại.

- [ ] **Step 1: Test lỗi** với nguồn camera giả (widget test, không dùng plugin thật): (a) trạng thái ban đầu hiện "Giữ yên máy để quét"; (b) khi giả lập khung đứng yên và `recognize` trả "Em đi học" → khung kết quả hiện "Em đi học" và nút "Dùng văn bản này" bật; (c) bấm nút → `showLiveScanPage` trả "Em đi học"; (d) `cameraFactory` ném lỗi quyền → thấy thông báo lỗi và nút quay lại, không ném ngoại lệ ra test; (e) rời màn gọi `dispose` của nguồn camera đúng một lần; (f) mô phỏng `AppLifecycleState.paused` → nguồn camera bị giải phóng, `resumed` → dựng lại.
- [ ] **Step 2: Chạy, mong đợi FAIL.**
- [ ] **Step 3: Cài đặt** theo Interfaces; `CameraLiveSource` không có test đơn vị với plugin thật (kiểm tra ở Task 8).
- [ ] **Step 4: Chạy test, mong đợi PASS; `flutter build apk --debug --split-per-abi --android-skip-build-dependency-validation` để chắc gói `camera` biên dịch được (lỗi AGP 9.1.0 < 9.1.1 đã biết, có từ trước, ghi vào kết quả chứ không sửa Gradle).**
- [ ] **Step 5: Commit** `feat(live-ocr): add live camera scan page [OCR-08]`.

---

### Task 4: Nút camera chọn "Quét trực tiếp" hoặc "Chụp ảnh"

**Files:**
- Modify: `lib/app/widgets/scan_action_card.dart`, `lib/app/handwriting_app.dart` (`HandwritingOcrPage`)
- Create: `lib/app/widgets/capture_mode_sheet.dart`
- Test: `test/capture_mode_sheet_test.dart`, bổ sung vào `test/widget_test.dart`

**Interfaces:**
- Consumes: `showLiveScanPage` (Task 3).
- Produces: `enum CaptureMode { capture, live }`; `Future<CaptureMode?> showCaptureModeSheet(BuildContext context)` — bảng dưới cùng với hai lựa chọn "Chụp ảnh" (giữ luồng hiện có) và "Quét trực tiếp".
- `ScanActionCard.onScanPressed` giữ tên; nút vẫn là một nút camera, bấm mở bảng chọn. `HandwritingOcrPage`: chọn `capture` chạy đúng luồng chụp cũ; chọn `live` gọi `showLiveScanPage(...)` và nếu trả về văn bản thì đưa văn bản đó vào đúng chỗ luồng hiện có nạp kết quả OCR để khởi động sửa chính tả (tìm trong `_readPhoto`, tách phần "nhận văn bản → hiển thị và sửa chính tả" thành hàm dùng chung cho cả hai chế độ; không đổi hành vi chế độ chụp).

- [ ] **Step 1: Test lỗi**: bấm nút camera → thấy hai lựa chọn "Chụp ảnh" và "Quét trực tiếp"; chọn "Chụp ảnh" → `PhotoSource.takePhoto` được gọi một lần (đối tượng giả); chọn "Quét trực tiếp" → mở `LiveScanPage` (truyền `cameraFactory` giả qua tham số kiểm thử của trang) và văn bản "Dùng văn bản này" xuất hiện trong ô kết quả và được chạy qua `SpellingCorrector`; đóng bảng chọn không chọn gì → không làm gì.
- [ ] **Step 2: Chạy, mong đợi FAIL.**
- [ ] **Step 3: Cài đặt.** Các test cũ trong `test/widget_test.dart` phải PASS không đổi (nếu một test cũ bấm nút quét trực tiếp rồi mong `takePhoto`, cập nhật nó để chọn "Chụp ảnh" trong bảng; ghi việc này vào báo cáo).
- [ ] **Step 4: `flutter test --no-pub`, `dart format`, `flutter analyze --no-pub`.**
- [ ] **Step 5: Commit** `feat(ocr): camera button chooses live scan or photo capture [OCR-08]`.

---

### Task 5: Chế độ chụp hiện ảnh và kết quả như màn Google Lens

**Files:**
- Modify: `lib/app/handwriting_app.dart` (`HandwritingOcrPage`), `lib/app/widgets/original_ocr_card.dart`
- Test: `test/widget_test.dart` (bổ sung)

**Interfaces:**
- Consumes: đường dẫn ảnh từ `PhotoSource.takePhoto()` (đã có trong `HandwritingOcrPage`).
- `OriginalOcrCard` nhận thêm tham số tuỳ chọn `String? imagePath` (mặc định null → hành vi cũ, không đổi); khi có thì hiện ảnh thu nhỏ (`Image.file`, `cacheWidth` ≤ 480, chạm để xem lớn bằng `InteractiveViewer` trong hộp thoại) phía trên dòng chữ nhận được. Với chế độ trực tiếp không có ảnh nên không hiện.

- [ ] **Step 1: Test lỗi**: sau khi chụp bằng `PhotoSource` giả trả đường dẫn một ảnh PNG nhỏ ghi vào thư mục tạm của test, thẻ kết quả có `Image` và văn bản nhận dạng; khi nhận văn bản từ chế độ trực tiếp, không có `Image`; tệp ảnh bị xoá hoặc không đọc được thì thẻ vẫn hiện văn bản (không ném lỗi, dùng `errorBuilder`).
- [ ] **Step 2: Chạy, mong đợi FAIL; Step 3: cài đặt; Step 4: chạy cả bộ test, mong đợi PASS.**
- [ ] **Step 5: Commit** `feat(ocr): show captured photo next to recognized text [OCR-08]`.

---

### Task 6: Dịch trên máy (mặc định tiếng Việt → tiếng Anh)

**Files:**
- Modify: `pubspec.yaml` (thêm `google_mlkit_translation` bằng `flutter pub add`), `lib/features/live_ocr/presentation/live_scan_page.dart`, `lib/app/handwriting_app.dart`, `lib/app/widgets/original_ocr_card.dart`
- Create: `lib/features/translation/domain/text_translator.dart`, `lib/features/translation/data/ml_kit_text_translator.dart`
- Test: `test/features/translation/translation_state_test.dart`, bổ sung `test/features/live_ocr/live_scan_page_test.dart`

**Interfaces:**
- Produces: `sealed class TranslationResult` với `TranslationOk(String text)`, `TranslationNeedsModelDownload()`, `TranslationFailed(Object error)`; `abstract interface class TextTranslator { Future<TranslationResult> translate(String text); }`.
- Produces: `final class MlKitTextTranslator implements TextTranslator { MlKitTextTranslator({TranslateLanguage source = TranslateLanguage.vietnamese, TranslateLanguage target = TranslateLanguage.english, bool allowDownload = true}); }` — kiểm tra mô hình bằng `OnDeviceTranslatorModelManager`; chưa có mô hình và tải lỗi (không mạng) → `TranslationNeedsModelDownload`. Văn bản rỗng → `TranslationOk('')` mà không gọi ML Kit. Ngôn ngữ nguồn/đích chỉ đặt ở hai hằng số này (giả định A1).
- `LiveScanPage` và `OriginalOcrCard` nhận `TextTranslator? translator` (null → ẩn nút dịch). Có công tắc "Dịch sang tiếng Anh" mặc định TẮT; bật thì dịch văn bản đang hiện (mỗi lần văn bản đổi, huỷ lần dịch cũ chưa xong) và hiện bản dịch dưới văn bản gốc; văn bản gốc luôn hiện. `TranslationNeedsModelDownload` → dòng "Cần mạng lần đầu để tải mô hình dịch (khoảng 30 MB)."; `TranslationFailed` → "Không dịch được."

- [ ] **Step 1: Test lỗi** với `TextTranslator` giả: bật công tắc → bản dịch hiện dưới văn bản gốc; văn bản đổi nhanh hai lần → chỉ kết quả của lần mới nhất được hiện (lần cũ trả muộn bị bỏ); `TranslationNeedsModelDownload` → hiện dòng "Cần mạng lần đầu…" và văn bản gốc vẫn hiện; `translator == null` → không có công tắc; văn bản rỗng → không gọi `translate`.
- [ ] **Step 2: Chạy, mong đợi FAIL; Step 3: cài đặt (`MlKitTextTranslator` không có test với plugin thật; kiểm tra thủ công ở Task 8).**
- [ ] **Step 4: Chạy bộ test, mong đợi PASS; build gỡ lỗi như Task 3.**
- [ ] **Step 5: Commit** `feat(translation): add optional on-device Vietnamese to English translation [OCR-08]`.

---

### Task 7: Hướng dẫn tích hợp trong README

**Files:**
- Modify: `README.md` (mục mới `## Tích hợp vào dự án khác`), `docs/kien-truc.md` (một đoạn về `live_ocr`, `translation` và `HandwritingOcrPage`)

**Interfaces:**
- Consumes: `lib/handwriting_ocr.dart`, `HandwritingOcrDependencies.production`, `HandwritingOcrPage` (Task 1); các cờ `OCR_*`.

- [ ] **Step 1: Viết mục README**, kiểm tra từng lệnh và đường dẫn có thật, gồm: (a) điều kiện (Flutter ≥ 3.47.9, Android minSdk ghi theo Task 3, iOS chưa kiểm chứng); (b) sao chép các thư mục nào (`lib/features/recognition`, `lib/features/spelling`, `lib/features/live_ocr`, `lib/features/translation`, `lib/app/widgets` cần thiết, `lib/handwriting_ocr.dart`) hoặc cách dùng như gói đường dẫn (`path:`) và dòng `dependencies` cần thêm; (c) khai báo `assets` trong `pubspec.yaml` (liệt kê đúng các `.onnx`, `word_vocab.json`, `char_vocab.json`, `vietocr_vocab.txt`) và cách tải model bằng `python tools/setup_ocr_models.py --source baseline` (model không nằm trong git); (d) quyền Android (`CAMERA`), `minSdk`, và lưu ý lỗi AGP đã biết; (e) mã mẫu ngắn nhúng `HandwritingOcrPage(photos:…, recognizer:…, corrector:…)` hoặc `HandwritingOcrDependencies.production()` vào một route của app khác; (f) các cờ `--dart-define=OCR_MAX_LINE_ASPECT`; (g) giới hạn: chưa kiểm chứng trên điện thoại thật, tốc độ quét trực tiếp chưa đo, dịch cần mạng lần đầu (~30 MB), `OCR_DESKEW` và `OCR_BEAM_WIDTH` không có tác dụng.
- [ ] **Step 2: Thử đúng hướng dẫn** trên một dự án Flutter mới tạo trong thư mục tạm bên ngoài repo (`flutter create` rồi làm theo README từng bước, dùng `path:` dependency); ghi kết quả thật (dựng được hay chưa, lỗi nào) vào `docs/ocr-improvement/ket-qua.md` mục `## Camera trực tiếp`. Nếu một bước không làm theo được thì sửa README, không giấu lỗi. Không commit dự án thử.
- [ ] **Step 3: `dart format`, kiểm tra liên kết tương đối trong README và `docs/kien-truc.md`.**
- [ ] **Step 4: Commit** `docs: add integration guide to README [OCR-08]`.

---

### Task 8: Kiểm tra trên emulator, bàn giao

**Files:**
- Modify: `docs/ocr-improvement/ket-qua.md` (mục `## Camera trực tiếp`), `docs/ocr-improvement/ban-giao-test-may-that.md` (phần kiểm tra camera trực tiếp và dịch), `coordination/handoffs/HANDOVER.md`, `coordination/tasks.md`

- [ ] **Step 1: Chạy kiểm tra cuối** (ghi `Chưa chạy` kèm lý do cho lệnh nào không chạy): `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze --no-pub` (16 cảnh báo cơ sở), `flutter test --no-pub`, test Python hiện có, `flutter build apk --debug --split-per-abi --android-skip-build-dependency-validation`.
- [ ] **Step 2: Thử trên emulator** (`flutter emulators --launch <id>`; camera ảo có cảnh giả): mở nút camera → bảng chọn → "Quét trực tiếp" → thấy xem trước, trạng thái "Giữ yên máy để quét" rồi "Đang đọc…"; ghi lại thời gian từ lúc đứng yên tới lúc có chữ (không đại diện cho điện thoại thật), bật dịch khi có mạng và khi không có mạng. Ghi nguyên văn kết quả, kể cả lỗi (ví dụ `takePicture` khi đang có luồng ảnh, hay quá giờ khởi tạo phiên 20 giây dẫn tới ML Kit). Không sửa pipeline OCR để "cho đẹp".
- [ ] **Step 3: Bổ sung `ban-giao-test-may-that.md`** mục kiểm tra trên điện thoại thật: độ trễ quét trực tiếp trên máy thật, nóng máy/pin sau 5 phút, chữ viết tay thật so với ML Kit, chất lượng dịch, cảnh có nhiều dòng.
- [ ] **Step 4: Thêm dòng HANDOVER (mục Công việc chung), cập nhật `coordination/tasks.md` OCR-08 thành "Chờ review", ghi "Chưa kiểm chứng trên điện thoại thật". Không push.**
- [ ] **Step 5: Commit** `docs(ocr): hand over camera live scan and translation for real-device validation [OCR-08]`.

---

## Tự rà soát

- **Phủ yêu cầu:** quét trực tiếp trên camera (Task 2–3), nút chọn trực tiếp/chụp (Task 4), chế độ chụp có ảnh và nhận diện như Lens (Task 5), dịch (Task 6), tài liệu tích hợp trong README (Task 1 và 7), kiểm tra và bàn giao (Task 8). Vẽ chữ chồng từng dòng lên khung hình là việc sau (giả định A3).
- **Nhất quán kiểu:** `LumaFrame`, `LiveCameraSource`, `LiveOcrController`, `LiveOcrStatus`, `FrameStabilityDetector` (Task 2) được Task 3 dùng đúng tên; `showLiveScanPage` (Task 3) được Task 4 dùng; `TextTranslator` và `TranslationResult` (Task 6) được Task 5 và 6 dùng; `HandwritingOcrPage` và `HandwritingOcrDependencies` (Task 1) được Task 7 viết vào README.
- **Điểm hở cần người xác nhận:** giả định A1 (ngôn ngữ dịch) và A3 (khung chữ cạnh dưới, chưa chồng lên từng dòng). Tốc độ thực tế của quét trực tiếp trên điện thoại thật chưa biết; nếu quá chậm, nên hạ `minInterval` mặc định hoặc chỉ quét theo yêu cầu, quyết định sau khi bạn kia đo.
