# Công nghệ, công cụ và thư viện sử dụng

Tài liệu này phân tích toàn bộ công nghệ, thư viện, mô hình AI và công cụ kỹ thuật đang được sử dụng trong dự án, giải thích lý do lựa chọn thay vì các phương án thay thế, cùng ưu điểm và nhược điểm thực tế trong ngữ cảnh **nhận dạng chữ viết tay tiếng Việt offline trên di động và nhúng vào app khác**.

Quay lại [Tổng quan kiến trúc & Quy ước tích hợp](../kien-truc.md) hoặc xem [Nhật ký quyết định thiết kế (ADR)](quyet-dinh-thiet-ke.md).

---

## Bảng tổng hợp Tech Stack

| Nhóm | Công nghệ / Thư viện / Công cụ | Phiên bản / Quy cách | Vai trò trong dự án | Phương án thay thế chính |
| --- | --- | --- | --- | --- |
| Nền tảng UI | Flutter & Dart + Material 3 | Flutter `>=3.47.9`, Dart `^3.13.7` | Giao diện chỉnh sửa, gạch chân lỗi, quét camera, barrel nhúng | Kotlin/Jetpack Compose, React Native, KMP |
| State & DI | `ChangeNotifier` + Constructor DI | Built-in Flutter SDK | Quản lý phiên sửa chính tả, quét trực tiếp, dịch và tiêm phụ thuộc | Riverpod, BLoC, Provider, GetX |
| Đồng thời | `Isolate.run` + `SerializedPhotoTextRecognizer` | Built-in Dart | Đưa tiền xử lý ảnh ra khỏi UI thread; tuần tự hóa gọi ONNX | Chạy trên UI thread, pool nhiều `OrtSession` |
| Quét giấy | `google_mlkit_document_scanner` | `^0.7.2` (`ScannerMode.base`) | Chụp và cắt viền trang giấy viết tay | Camera thuần, tự viết OpenCV tìm viền, `ScannerMode.full` |
| Dự phòng ảnh | `image_picker` | `^1.2.4` | Fallback camera hệ thống + khôi phục ảnh (`retrieveLostData`) | Chỉ dùng Document Scanner, viết Intent Android native |
| Quét trực tiếp | `camera` (CameraX) | `^0.12.2` | Luồng YUV420 (mặt phẳng Y 32×32 @ 6 fps) & chụp tĩnh | `camerawesome`, PlatformView CameraX tự viết |
| Runtime AI | `flutter_onnxruntime` | `^1.10.0` (CPU, tắt KleidiAI) | Chạy offline 3 model OCR và 1 model sửa chính tả | `tflite_flutter`, PyTorch Mobile / ExecuTorch, NCNN, Cloud API |
| Phát hiện dòng | `PP-OCRv4 DBNet` (ONNX) | `ch_PP-OCRv4_det_infer.onnx` (~4.75 MB) | Phát hiện vùng/hộp dòng chữ sau khi khử ô ly | CRAFT, EAST, Google ML Kit Layout, Tesseract |
| Nhận dạng chữ | `VietOCR FP16` (ONNX) | Encoder ~56.7 MB + Decoder ~19.8 MB | Nhận dạng chuỗi chữ viết tay tiếng Việt có dấu | Chỉ dùng ML Kit Latin, PaddleOCR Rec, Cloud Vision LLM |
| OCR dự phòng | `google_mlkit_text_recognition` | `^1.0.3` (`latin`) | Fallback tự động khi VietOCR lỗi/timeout + `assembleLines` | Không có fallback (trả lỗi trực tiếp) |
| Xử lý ảnh | `image` + thuật toán thuần Dart | `^4.3.0` | Giải mã EXIF + khử ô ly $O(W \times H)$ + bicubic Keys `a=-0.5` | `opencv_dart` (OpenCV C++ JNI) |
| Sửa chính tả | `HierarchicalSC` (`ONNX INT8`) + Quy tắc Dart | `spelling_best_int8.onnx` (~30.6 MB) | Gợi ý sửa lỗi theo ngữ cảnh (AI) + cụm từ cố định (Rule) | PhoBERT/ViT5, Cloud LLM API, từ điển SymSpell |
| Chuẩn hóa chữ | `unorm_dart` | `^0.3.4` | Chuẩn hóa Unicode NFC và vị trí dấu tiếng Việt | Tự viết bảng chuẩn hóa Unicode, bỏ chuẩn hóa |
| Dịch trên máy | `google_mlkit_translation` | `^1.0.3` | Dịch tùy chọn tiếng Việt → tiếng Anh offline | Google Cloud Translate, nhúng model NMT ONNX |
| Tooling & Build | Python (PyTorch, ONNX Runtime, NumPy, Pillow), Gradle KTS, R8/ProGuard | Python `>=3.10`, Java 17, `flutter_lints ^6.0.0` | Export INT8, tải/kiểm tra SHA-256 model, benchmark CER/WER, build Android | Viết benchmark bằng Dart thuần, gửi thẳng model FP32 |

---

## Nhóm 1 — Nền tảng, Giao diện & Quản lý trạng thái

### 1.1. Flutter & Dart + Material 3 (`ThemeExtension`)

- **Đang dùng làm gì:** Xây dựng toàn bộ UI (`lib/app/`, `lib/features/live_ocr/presentation/`, `lib/features/translation/presentation/`), bộ controller chỉnh sửa văn bản có gạch chân lượn sóng đỏ (`SpellingTextEditingController`), cấu hình `height: 1.65` và `SpellingThemeColors` (`ThemeExtension`) tối ưu cho dấu nặng/dấu kép tiếng Việt.
- **Phương án thay thế:** Kotlin + Jetpack Compose (Android native), React Native, Kotlin Multiplatform.
- **Lý do chọn:** Dự án đích cần nhúng trực tiếp vào ứng dụng Flutter có sẵn; việc viết phần lớn logic tiền xử lý, tokenizer, quy tắc chính tả và phát hiện khung đứng yên bằng **Dart thuần** giúp chia sẻ mã dễ dàng qua một file barrel (`lib/handwriting_ocr.dart`) mà không phải viết bridge JavaScript hay duy trì SDK Android AAR riêng.
- **Ưu điểm:**
  - Tùy biến sâu `TextField` qua `TextEditingController.buildTextSpan` để vẽ gạch chân lỗi mượt mà mà vẫn giữ bộ gõ tiếng Việt (Telex/VNI).
  - Toàn bộ nghiệp vụ chạy trong cùng một codebase Dart, dễ viết unit/widget test (`236` test chạy không cần máy ảo).
- **Nhược điểm:**
  - Xử lý ma trận ảnh nặng bằng Dart chậm hơn C++ JNI nếu không tối ưu vòng lặp.
  - Repo hiện chỉ cấu hình Android (`ios/` chưa tồn tại).

### 1.2. `ChangeNotifier` + Constructor Dependency Injection (không dùng Riverpod/BLoC)

- **Đang dùng làm gì:** `SpellingSessionController`, `LiveOcrController`, `TranslationSession` kế thừa `ChangeNotifier`; `HandwritingOcrPage` nhận trực tiếp `PhotoSource`, `PhotoTextRecognizer`, `SpellingCorrector`, `TextTranslator` (gom sẵn qua `HandwritingOcrDependencies.production()`).
- **Phương án thay thế:** Riverpod, `flutter_bloc`, Provider, GetX, `get_it`.
- **Lý do chọn:** Mục tiêu quan trọng của dự án là **tích hợp dễ dàng vào dự án Flutter của người khác**. Nếu thư viện áp đặt `ProviderScope` (Riverpod) hoặc phụ thuộc `flutter_bloc` với phiên bản cụ thể, app đích rất dễ bị xung đột phiên bản dependency hoặc phải sửa cây widget gốc.
- **Ưu điểm:**
  - Zero external state-management dependency; không xung đột với kiến trúc sẵn có của app đích.
  - Dễ thay thế từng thành phần bằng giả lập (`FakeOcrRoute`) khi viết test hoặc preview UI.
- **Nhược điểm:**
  - Người tích hợp tự chịu trách nhiệm giữ vòng đời instance (`HandwritingOcrDependencies.production()` phải đặt trong `State`, không đặt trong `build()`).
  - Thiếu cơ chế quản lý scope tự động trên cây widget phức tạp như Riverpod.

### 1.3. `Isolate.run` và Hàng đợi `SerializedPhotoTextRecognizer`

- **Đang dùng làm gì:** `VietOcrPhotoTextRecognizer` dùng `Isolate.run` cho `HandwritingImagePreprocessor.preprocess`; `HandwritingOcrPage` bọc `PhotoTextRecognizer` bằng `SerializedPhotoTextRecognizer` để xếp hàng FIFO mọi yêu cầu OCR từ cả chế độ chụp ảnh và quét trực tiếp.
- **Phương án thay thế:** Chạy tiền xử lý trực tiếp trên UI isolate, hoặc tạo nhiều `OrtSession` chạy song song.
- **Lý do chọn:** Giải mã JPEG, resize bicubic và khử lưới ô ly có thể mất hàng trăm ms; chạy trên UI thread sẽ làm đứng hoạt ảnh loading. Ngược lại, gọi song song hai lần suy luận lên cùng bộ `OrtSession` của DBNet/VietOCR dễ gây tranh chấp bộ nhớ hoặc lỗi trạng thái phiên.
- **Ưu điểm:** Giữ UI phản hồi mượt mà; đảm bảo an toàn đồng thời chỉ với 1 bộ session ONNX (~81 MB model OCR).
- **Nhược điểm:** `Isolate.run` sao chép buffer `Uint8List`/`Float32List` qua biên isolate một lần mỗi ảnh; nếu người dùng rời `LiveScanPage` giữa chừng, lần nhận dạng đang chạy vẫn hoàn tất ở nền (bỏ kết quả) và làm lần quét kế tiếp phải đợi.

---

## Nhóm 2 — Thu nhận ảnh & Camera

### 2.1. `google_mlkit_document_scanner` (`^0.7.2`, `ScannerMode.base`)

- **Đang dùng làm gì:** Mở giao diện quét tài liệu chuẩn Android cho thao tác chụp trang giấy viết tay (`DocumentScannerPhotoSource`), cho phép chọn từ thư viện ảnh (`isGalleryImport: true`, `pageLimit: 1`).
- **Phương án thay thế:** Mở camera thường bắt người dùng tự căn, tự viết màn crop + phát hiện viền giấy bằng OpenCV, hoặc dùng `ScannerMode.full`.
- **Lý do chọn:** `DocumentScanner` giải quyết sẵn căn chỉnh phối cảnh, cắt viền trang giấy và tự phát hiện trang mà không cần tự code UI camera phức tạp. Chọn `ScannerMode.base` thay vì `ScannerMode.full` vì chế độ `full` áp dụng các bộ lọc tăng tương phản/tẩy nền mạnh vốn có nguy cơ xóa mất nét chữ viết tay mờ hoặc dấu huyền/chấm nhỏ của tiếng Việt; việc khử lưới ô ly đã được xử lý chủ động ở `HandwritingImagePreprocessor`.
- **Ưu điểm:** Trải nghiệm chụp trang giấy chuyên nghiệp, cắt thẳng vùng vở tự động, có hỗ trợ chọn ảnh từ máy.
- **Nhược điểm:** Phụ thuộc Google Play Services trên Android; không hỗ trợ cấu hình sâu từng tham số camera; chỉ hỗ trợ Android trong phạm vi repo này.

### 2.2. `image_picker` (`^1.2.4`)

- **Đang dùng làm gì:** Đóng vai trò `PhotoSource` dự phòng trong `DocumentScannerPhotoSource` khi scanner lỗi, và cung cấp `retrieveLostData()` trong `recoverPhoto()` để khôi phục ảnh nếu Android thu hồi `MainActivity` khi thiếu RAM lúc chụp.
- **Phương án thay thế:** Chỉ dùng `DocumentScanner` hoặc viết `MethodChannel` gọi Intent camera Android thủ công.
- **Lý do chọn:** Trên các máy Android RAM thấp, mở Intent camera ngoài có thể khiến hệ điều hành giết process Flutter. `image_picker` xử lý sẵn cơ chế khôi phục ảnh sau khi Activity khởi động lại.
- **Nhược điểm:** Ảnh từ camera hệ thống không được tự động cắt viền tài liệu như `DocumentScanner`.

### 2.3. `camera` (`^0.12.2`, `camera_android_camerax`)

- **Đang dùng làm gì:** Cung cấp luồng xem trước trực tiếp và stream YUV420 trong `CameraLiveSource` (`ResolutionPreset.medium`, `enableAudio: false`) cho chế độ quét trực tiếp (`LiveScanPage`).
- **Phương án thay thế:** `camerawesome`, viết `PlatformView` CameraX native.
- **Lý do chọn:** Gói chính thức của Flutter team, có sẵn `startImageStream` trả mặt phẳng Y (`YUV420`) để `FrameStabilityDetector` tính độ đứng yên 32×32 mà không cần chuyển đổi màu ở phía native.
- **Nhược điểm (đã ghi nhận trong repo):**
  - Plugin chuyển mọi khung hình từ Android sang Dart qua platform channel trước khi `_minFrameGap` (`167 ms`, ~6 fps) bỏ bớt, có thể gây giật trên thiết bị yếu.
  - Gói `camera_android_camerax` tự động gộp quyền `RECORD_AUDIO` và `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion=28`) vào manifest dù app đặt `enableAudio: false`.

---

## Nhóm 3 — Xử lý ảnh & Nhận dạng chữ viết tay Offline (OCR)

### 3.1. `flutter_onnxruntime` (`^1.10.0`)

- **Đang dùng làm gì:** Runtime thống nhất chạy 4 mô hình ONNX offline trên thiết bị: `ch_PP-OCRv4_det_infer.onnx`, `vietocr_encoder_fp16.onnx`, `vietocr_decoder_fp16.onnx` và `spelling_best_int8.onnx`.
- **Phương án thay thế:** TensorFlow Lite (`tflite_flutter`), PyTorch Mobile / ExecuTorch, NCNN / MNN, gọi API OCR trên server.
- **Lý do chọn:** Cả VietOCR (PyTorch Transformer/VGG) và mô hình sửa chính tả `HierarchicalSC` (PyTorch) đều xuất sang định dạng **ONNX** rất thuận lợi mà không cần chuyển đổi lại kiến trúc sang TensorFlow hay giữ nguyên thư viện PyTorch cồng kềnh. Dùng chung một runtime giúp giảm độ phức tạp tích hợp native và dung lượng thư viện `.so`.
- **Ưu điểm:**
  - Chạy **100% offline**, bảo mật ảnh giấy viết tay của người dùng và không tốn chi phí server.
  - Hỗ trợ `FP16` (OCR) và `INT8` (Chính tả) trong cùng một engine.
  - Hỗ trợ đọc trực tiếp từ Flutter asset (`createSessionFromAsset`).
- **Nhược điểm & đánh đổi thực tế:**
  - Tăng kích thước APK đáng kể (bản debug `arm64-v8a` ~215 MB, release ~150.9 MiB khi đóng gói đủ model và native libs).
  - Phải cấu hình thủ công `OrtProvider.CPU` và **`{'mlas.disable_kleidiai': '1'}`** để tránh lỗi treo vô hạn trên nhân ARM KleidiAI.
  - Thời gian khởi tạo nguội (cold start) lần đầu lớn (đã từng vượt `20 giây` trên máy ảo x86_64 API 36).
  - Bắt buộc khai báo ProGuard `-keep class ai.onnxruntime.** { *; }` nếu bật minify release.

### 3.2. Pipeline 2 giai đoạn `PP-OCRv4 DBNet` + `VietOCR FP16` (so với ML Kit / Tesseract / VLM)

- **Đang dùng làm gì:**
  - `PP-OCRv4 DBNet` (~4.75 MB): phát hiện tọa độ các dòng chữ trên trang giấy sau khi khử ô ly.
  - `VietOCR FP16` (`vietocr_htr_v2` fine-tune hoặc bản baseline HuggingFace, Encoder ~56.7 MB + Decoder ~19.8 MB): nhận dạng chính xác từng dòng chữ viết tay tiếng Việt có đủ 233 token.
- **Phương án thay thế:** Chỉ dùng `google_mlkit_text_recognition`, Tesseract OCR, PaddleOCR Recognition đa ngôn ngữ, hoặc Vision LLM (Gemini/GPT Vision qua API).
- **Lý do chọn:**
  - Google ML Kit (Latin) và Tesseract chủ yếu tối ưu cho chữ in; với chữ viết tay tiếng Việt có nhiều dấu phụ và dấu thanh chồng nhau (`ắ`, `ộ`, `ử`, `ữ`...) tỷ lệ nhầm dấu rất cao.
  - Vision LLM trên cloud cho chất lượng tốt nhưng vi phạm yêu cầu **offline**, độ trễ mạng cao và phát sinh chi phí API.
  - Tách **DBNet** (phát hiện dòng) + **VietOCR** (chuyên biệt tiếng Việt) và lượng tử hóa **FP16** giúp giảm một nửa dung lượng so với FP32 trong khi bảo toàn độ chính xác dấu thanh.
- **Ưu điểm:**
  - Độ chính xác trên ảnh tổng hợp nhóm `paired` đạt **Micro-CER 1.89%** (`clear` 1.64%, `grid` 1.28%); với bản `v2` kết hợp sửa chính tả trên ảnh vở ô ly mẫu đọc được câu tiếng Việt có dấu chính xác.
  - Khi kết hợp cắt dòng dài (`OCR_MAX_LINE_ASPECT=16`), Micro-CER nhóm `long_line` giảm từ **47.54% xuống 24.11%**.
- **Nhược điểm:**
  - Giải mã tự hồi quy từng bước (`maxDecodeSteps = 128`) tốn nhiều thời gian CPU khi dòng dài; decoder đôi khi dừng sớm (`<eos>`) trên câu dài chưa giải quyết triệt để.
  - Chọn Greedy decoding thay vì Beam Search (`beamWidth = 3`) vì qua benchmark Beam Search tăng thời gian giải mã **3.46 lần** nhưng CER chỉ cải thiện `0.12` điểm % (`4.50% → 4.38%`).
  - Chất lượng trên bộ ảnh viết tay thực tế đa dạng người viết (`OCR-03`) vẫn cần đo kiểm chứng trên điện thoại thật.

### 3.3. `google_mlkit_text_recognition` (`^1.0.3`, `TextRecognitionScript.latin`)

- **Đang dùng làm gì:** Lớp **OCR dự phòng** (`MlKitPhotoTextRecognizer`) chỉ kích hoạt khi `VietOcrPhotoTextRecognizer` ném ngoại lệ, thiếu model hoặc quá timeout, kèm thuật toán `assembleLines` sắp xếp lại các dòng theo tọa độ hàng.
- **Phương án thay thế:** Không dùng ML Kit, báo lỗi thẳng lên UI khi VietOCR lỗi.
- **Lý do chọn:** Tiếng Việt thuộc nhóm ký tự Latin được ML Kit hỗ trợ sẵn; chi phí tích hợp nhỏ nhưng bảo đảm ứng dụng không "chết trắng" nếu khởi động nguội ONNX trên một thiết bị yếu vượt `20 giây`.
- **Ưu điểm:** Khởi động nhanh, ổn định, có sẵn trong hệ sinh thái ML Kit đang dùng chung cho Document Scanner.
- **Nhược điểm:** Nhận dạng chữ viết tay tiếng Việt kém hơn VietOCR chuyên biệt; khiến APK thêm phụ thuộc thư viện text recognition (cần `-dontwarn com.google.mlkit.vision.text.**` trong ProGuard).

### 3.4. `image` (`^4.3.0`) + Tiền xử lý thuần Dart (`HandwritingImagePreprocessor`)

- **Đang dùng làm gì:** `package:image` dùng để giải mã JPEG/PNG và xoay ảnh đúng hướng EXIF (`img.bakeOrientation`). Sau đó, mã Dart thuần thực hiện resize **bicubic Keys (`a = -0.5`)** khử răng cưa và khử lưới ô ly vở bằng thuật toán cửa sổ trượt tách biệt $O(W \times H)$ (`suppressGridAndNoise`).
- **Phương án thay thế:** `opencv_dart` (OpenCV C++ qua FFI/JNI) hoặc dùng hàm resize có sẵn của `package:image`.
- **Lý do chọn:**
  - Không dùng `opencv_dart` để tránh kéo thêm hàng chục MB thư viện native C++ OpenCV cho mọi ABI chỉ để chạy vài phép lọc ảnh cơ bản, và giúp công tác tích hợp sao chép mã Dart đơn giản hơn nhiều.
  - Không dùng hàm resize mặc định của `package:image` vì không khử răng cưa khi thu nhỏ, gây sai lệch tensor đầu vào tới `0.2235` so với PIL lúc huấn luyện; tự cài `_resizeRgbAntialiasedBicubic` (Keys `a=-0.5`) đưa sai lệch xuống **`0.0078`**.
- **Ưu điểm:** Đồng nhất gần như tuyệt đối với pipeline huấn luyện/benchmark Python (`ocr_benchmark_runner.py`), không thêm phụ thuộc native C++.
- **Nhược điểm:** Chạy hoàn toàn trên CPU Dart (dù đã đưa vào `Isolate.run` và tối ưu $O(W \times H)$), tốc độ vẫn chậm hơn SIMD/OpenCV C++ trên ảnh độ phân giải rất lớn.

---

## Nhóm 4 — Sửa chính tả tiếng Việt Offline & Xử lý chuỗi

### 4.1. Mô hình `HierarchicalSC` (`ONNX INT8`) + Bộ kết hợp lai (`HybridOfflineSpellingCorrector`)

- **Đang dùng làm gì:** `OnnxSpellingCorrector` chạy mô hình `HierarchicalSC` đã lượng tử hóa động **INT8** (`spelling_best_int8.onnx`, ~30.6 MB, có nhúng sẵn `softmax` và `argmax` trong đồ thị ONNX), kết hợp song song với bộ quy tắc cụm từ Dart (`VietnameseSpellingCorrector`) trong `HybridOfflineSpellingCorrector`.
- **Phương án thay thế:** Mô hình Transformer tiếng Việt cỡ lớn (PhoBERT, BartPho, ViT5), API LLM trên cloud, hoặc chỉ dùng từ điển + khoảng cách sửa (SymSpell/Levenshtein).
- **Lý do chọn:**
  - Các mô hình seq2seq/Transformer lớn (PhoBERT/BartPho > 400 MB) quá nặng để nhúng cùng lúc với VietOCR FP16 trên điện thoại tầm trung.
  - Từ điển đơn âm tiết không phân biệt được lỗi theo ngữ cảnh (như *"học xinh"* vs *"rất xinh"*).
  - `HierarchicalSC` kết hợp cả **word-level (`word_vocab.json`)** và **char-level (`char_vocab.json`)**, sau khi lượng tử hóa INT8 chỉ còn **30.61 MB** với độ lệch xác suất tối đa chỉ **`0.0001`** (`9.40 ms/câu` trên CPU desktop lúc export).
  - Nhúng `softmax` và `argmax` trực tiếp vào đồ thị ONNX giúp giảm dữ liệu truyền qua FFI từ ~23 MB logit mỗi câu xuống còn ~2.3 KB (`err_probs` và `corr_ids`).
- **Ưu điểm:**
  - Chạy realtime offline với debounce `350 ms` và **LRU Cache 128 mục**.
  - Kết hợp được độ chính xác chắc chắn của quy tắc cụm từ cố định (được ưu tiên giữ nếu chồng lấn) và khả năng bắt ngữ cảnh tổng quát của AI.
  - Có cơ chế fallback sạch: nếu thiếu file thật (dùng file giữ chỗ 0 byte) hoặc timeout, app vẫn hoạt động với bộ quy tắc.
- **Nhược điểm:**
  - Giới hạn chiều dài đoạn tối đa `192` từ (`maxLen`) và `24` ký tự/từ (`maxWordLen`).
  - Các từ ngoài từ điển (`<unk>`) phụ thuộc vào đặc trưng ký tự và ngữ cảnh; độ chính xác thực tế sau sửa chính tả vẫn có thể tăng nhẹ CER nếu OCR gốc bị nhiễu nặng (trên benchmark mẫu từng ghi nhận raw CER 8.70% → post-spelling 9.18% ở cấu hình baseline trước đó).
  - File `spelling_best_int8.onnx` không lưu trong git do dung lượng ~30.6 MB.

### 4.2. `unorm_dart` (`^0.3.4`)

- **Đang dùng làm gì:** Chuẩn hóa chuỗi đầu vào về dạng **Unicode NFC** trong `VietnameseTokenizer.normalizeToken` trước khi chuẩn hóa vị trí dấu kiểu mới (`òa → oà`, `óa → oá`, `ùy → uỳ`...).
- **Phương án thay thế:** Không chuẩn hóa (giả định mọi bàn phím và OCR đều trả NFC), hoặc tự viết bảng ghép ký tự NFD → NFC.
- **Lý do chọn:** Bàn phím iOS/macOS, bộ gõ hoặc kết quả copy-paste đôi khi sinh Unicode tổ hợp (NFD), làm lệch tra cứu `word_vocab.json`/`char_vocab.json` hoặc sai đếm chỉ số. `unorm_dart` là gói Dart thuần nhẹ, chuẩn hóa chuẩn Unicode mà không cần native code.
- **Ưu điểm:** Nhỏ gọn, thuần Dart, đảm bảo nhất quán giữa dữ liệu huấn luyện Python và runtime Dart.
- **Nhược điểm:** Thêm một dependency nhỏ; khi chuẩn hóa dấu kiểu cũ sang mới phải bảo đảm không làm lệch offset UTF-16 gốc trên `TextField` (hiện `VietnameseTokenizer` tách riêng `raw` để giữ offset gốc và `normalized` để đưa vào model).

---

## Nhóm 5 — Dịch trên thiết bị

### 5.1. `google_mlkit_translation` (`^1.0.3`)

- **Đang dùng làm gì:** `MlKitTextTranslator` dịch tùy chọn văn bản gốc từ tiếng Việt (`vi`) sang tiếng Anh (`en`) ngay trên thiết bị khi người dùng bật công tắc dịch.
- **Phương án thay thế:** Gọi Google Cloud Translate / DeepL API, hoặc nhúng thêm mô hình dịch NMT (như MarianMT / NLLB) vào APK dưới dạng ONNX.
- **Lý do chọn:** Nhúng thêm mô hình NMT ONNX sẽ đẩy kích thước APK (vốn đã ~150+ MB) lên quá mức chấp nhận được cho một tính năng phụ. Google ML Kit Translation tải riêng mô hình ngôn ngữ theo nhu cầu (on-demand) ở lần bật đầu tiên (mặc định qua Wi-Fi), sau đó chạy hoàn toàn offline miễn phí.
- **Ưu điểm:** Không tăng dung lượng APK cài đặt ban đầu cho người không dùng dịch; chạy offline sau lần tải đầu; API bất đồng bộ gọn gàng.
- **Nhược điểm:**
  - Lần đầu sử dụng bắt buộc cần mạng (mặc định Wi-Fi).
  - Hiện mặc định cố định chiều `vi → en` (`kTranslationSourceLanguage`, `kTranslationTargetLanguage`) và **chưa kiểm chứng đầy đủ trên điện thoại thật ở tình huống mất mạng**.

---

## Nhóm 6 — Công cụ Export, Benchmark, Kiểm thử & Build Android

### 6.1. Hệ công cụ Python (`tools/*.py` với PyTorch, ONNX Runtime, NumPy, Pillow)

- **Đang dùng làm gì:**
  - `tools/export_spelling_onnx.py`: Wrap `HierarchicalSC` kèm `softmax`/`argmax`, export sang ONNX opset 18, lượng tử hóa động INT8 và xuất `word_vocab.json`, `char_vocab.json`.
  - `tools/setup_ocr_models.py`: Tải/nạp model OCR từ thư mục export `v2` hoặc HuggingFace (`baseline`) và đối chiếu kích thước/SHA-256.
  - `tools/make_vi_coverage_set.py`: Sinh bộ ảnh tổng hợp 165 mẫu (gồm nhóm `paired`, `long_line`, `letters`) từ font Windows phủ đủ chữ cái và dấu tiếng Việt.
  - `tools/ocr_benchmark_runner.py` & `tools/benchmark_ocr.py` & `tools/diagnose_ocr_samples.py`: Tái hiện chính xác từng phép toán tiền xử lý của Dart (`_dart_round`, bicubic Keys `a=-0.5`, khử ô ly) trên desktop để đo CER/WER và chẩn đoán lỗi theo ký tự trước khi build APK.
- **Phương án thay thế:** Viết công cụ đo và export rời rạc hoặc chỉ kiểm thử thủ công trên điện thoại.
- **Lý do chọn:** Hệ sinh thái PyTorch/ONNX/Pillow trên Python giúp lặp nhanh thử nghiệm thuật toán (như thử deskew, beam search, cắt dòng dài) và đo hàng trăm ảnh trong vài giây, đặt cổng kiểm soát chất lượng trước khi port code sang Dart.
- **Ưu điểm:** Có kiểm thử parity giữa Python và Dart (`tools/test_ocr_benchmark_runner.py`, `tools/test_ocr_pipeline.py`), tránh tình trạng sửa thuật toán mà không biết tác động lên CER.
- **Nhược điểm:** Đòi hỏi môi trường Python có đủ thư viện khi chạy benchmark hoặc export; cần giữ đồng bộ logic giữa Python (`ocr_benchmark_runner.py`) và Dart (`handwriting_image_preprocessor.dart`). *(Lưu ý nhỏ: `tools/setup_ocr_models.py` hiện vẫn còn đường dẫn `SCRATCH_CACHE_DIR` cục bộ từ quá trình phát triển trước đây.)*

### 6.2. Kiểm thử & Build Android (`flutter_test`, `integration_test`, `flutter_lints`, Gradle KTS, ProGuard/R8)

- **Đang dùng làm gì:**
  - `flutter_test` + `integration_test`: `236` unit/widget test bằng Dart giả lập camera/ONNX chạy nhanh, cộng `6` integration test trên emulator với model ONNX thật (`test/fixtures/ocr/`).
  - `flutter_lints` (`^6.0.0`) & `dart format`: Giữ chuẩn mã nguồn thống nhất cho nhóm hai thành viên và các agent.
  - Gradle Kotlin DSL (`android/app/build.gradle.kts`) & `android/app/proguard-rules.pro`: Cấu hình Java 17, giữ JNI binding cho `ai.onnxruntime.**` và tắt cảnh báo script không dùng của ML Kit khi R8 minify release.
- **Ưu điểm:** Phát hiện sớm hồi quy logic (tokenizer UTF-16, dịch chuyển suggestion, hàng đợi OCR) mà không cần cắm thiết bị liên tục.
- **Nhược điểm:** `test/fixtures/ocr/` nằm trong mục `assets:` của `pubspec.yaml` (khoảng 129 KB), nhưng khi tích hợp vào app khác theo Bước 1–3 của `README.md` thì không cần mang theo; kiểm tra AGP `9.1.0` trên một số máy cài Flutter 3.50.1 cần cờ `--android-skip-build-dependency-validation` hoặc nâng AGP lên `>= 9.1.1`.
