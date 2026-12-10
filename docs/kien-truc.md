# Kiến trúc hệ thống OCR chữ viết tay & sửa chính tả tiếng Việt

Đã soạn lại `README.md` theo hướng dẫn tích hợp từng bước; tài liệu này là điểm vào chính của **bộ tài liệu kiến trúc**, mô tả cấu trúc mô-đun, 4 luồng xử lý cốt lõi, cơ chế chịu lỗi/đồng thời và các giao diện tích hợp (public contracts) của hệ thống.

## Mục lục bộ tài liệu kiến trúc

| Tài liệu | Nội dung chính |
| --- | --- |
| [Kiến trúc hệ thống & Quy ước tích hợp](kien-truc.md) *(tài liệu này)* | Phân lớp Feature-First, sơ đồ luồng dữ liệu, cơ chế fallback/timeout và hợp đồng giao diện công khai. |
| [Công nghệ, công cụ & thư viện](kien-truc/cong-nghe-va-thu-vien.md) | Phân tích chi tiết từng thư viện, mô hình AI và công cụ đang dùng: lý do chọn, phương án thay thế, ưu điểm & nhược điểm. |
| [Nhật ký quyết định thiết kế (ADR)](kien-truc/quyet-dinh-thiet-ke.md) | Ghi lại 7 quyết định kiến trúc cốt lõi, bối cảnh, phương án bị loại và hệ quả kỹ thuật. |

---

## Tổng quan kiến trúc & Phân lớp

Hệ thống tổ chức theo mô hình **Feature-First kết hợp phân lớp sạch nhẹ** (`app` / `presentation` → `application` → `domain` ← `data`). Điểm xuất công khai duy nhất cho bên ngoài là file barrel [`lib/handwriting_ocr.dart`](../lib/handwriting_ocr.dart).

```mermaid
flowchart TB
    Entry["Điểm vào công khai: lib/handwriting_ocr.dart"]
    DI["HandwritingOcrDependencies.production()"]
    UI["lib/app/ — HandwritingOcrPage & Widgets"]

    subgraph Features["Các mô-đun tính năng (lib/features/)"]
        Rec["recognition — Chụp ảnh, tiền xử lý, DBNet + VietOCR ONNX, ML Kit fallback"]
        Live["live_ocr — Camera YUV420, FrameStabilityDetector, LiveScanPage"]
        Spell["spelling — SpellingSessionController, HybridOfflineSpellingCorrector"]
        Trans["translation — TranslationSession, MlKitTextTranslator"]
    end

    Queue["SerializedPhotoTextRecognizer (Hàng đợi FIFO)"]
    Models["Assets Offline: DBNet + VietOCR FP16 + Spelling INT8 + Vocab"]

    Entry --> DI
    Entry --> UI
    DI --> Rec
    DI --> Spell
    DI --> Trans
    UI --> Live
    UI --> Queue
    Live --> Queue
    Queue --> Rec
    UI --> Spell
    UI --> Trans
    Rec --> Models
    Spell --> Models
```

### Cấu trúc mô-đun và phân công

| Mô-đun | Vị trí | Trách nhiệm chính | Phụ trách (theo kế hoạch nhóm) |
| --- | --- | --- | --- |
| Màn hình chính & DI | `lib/app/` | `HandwritingOcrPage`, `HandwritingOcrDependencies`, thanh gợi ý, thẻ văn bản gốc, gạch chân lượn sóng, Material 3 theme | Thành viên 1, Thành viên 2 review |
| Chụp & Nhận dạng OCR | `lib/features/recognition/` | Quét tài liệu/chụp ảnh, tiền xử lý khử ô ly trong Isolate, phát hiện dòng DBNet, nhận dạng VietOCR ONNX, fallback ML Kit | Thành viên 1 |
| Quét trực tiếp | `lib/features/live_ocr/` | Luồng YUV420 (luma 32×32 @ 6 fps), phát hiện khung đứng yên, chụp tự động không xếp hàng | Nhóm chung |
| Chính tả tiếng Việt | `lib/features/spelling/` | Tokenizer UTF-16, mô hình `ONNX INT8`, quy tắc cụm từ Dart, bộ kết hợp lai, debounce 350 ms | Thành viên 2 |
| Dịch trên thiết bị | `lib/features/translation/` | Dịch tùy chọn tiếng Việt → tiếng Anh offline qua Google ML Kit | Nhóm chung |

---

## Chi tiết 4 luồng xử lý cốt lõi

### 1. Luồng chụp ảnh & OCR chữ viết tay offline

```mermaid
flowchart LR
    A["CaptureModeSheet"] --> B["DocumentScannerPhotoSource (ScannerMode.base)"]
    B -->|Lỗi hoặc không khả dụng| C["ImagePickerPhotoSource + recoverPhoto()"]
    B -->|Đường dẫn ảnh| D["SerializedPhotoTextRecognizer (FIFO)"]
    C --> D
    D --> E["Isolate.run: HandwritingImagePreprocessor"]
    E --> F["DBNet (ch_PP-OCRv4_det_infer.onnx)"]
    F --> G["extractLineBoxes + _suppressContainedBoxes"]
    G -->|"width/height > 16"| H["splitWideBoxes (OCR_MAX_LINE_ASPECT)"]
    G -->|"Bình thường"| I["VietOCR Encoder + Decoder FP16 (Greedy <= 128 bước)"]
    H --> I
    I -->|Thành công| J["Văn bản OCR gốc + VietOcrMetrics"]
    F -->|Lỗi / Timeout| K["MlKitPhotoTextRecognizer (Latin + assembleLines)"]
    I -->|Lỗi / Timeout| K
    K --> J
```

1. **Thu nhận ảnh (`PhotoSource`)**: `DocumentScannerPhotoSource` mở quét tài liệu ở chế độ `ScannerMode.base` (tránh các bộ lọc hậu kỳ mạnh của `full` làm mất nét mực mờ hoặc dấu thanh). Khi nền tảng báo lỗi không phải hủy, hệ thống tự động lùi về `ImagePickerPhotoSource`. Khi khởi tạo màn hình, `recoverPhoto()` gọi `retrieveLostData()` trên Android để khôi phục ảnh nếu Activity bị hệ thống thu hồi trong lúc mở camera.
2. **Tiền xử lý trong Isolate (`HandwritingImagePreprocessor`)**: Chạy qua `Isolate.run` để không chặn UI thread:
   - Giải mã và xoay ảnh theo EXIF (`img.bakeOrientation`).
   - Thu nhỏ giữ tỷ lệ sao cho cạnh dài tối đa `1280px` cho ảnh làm việc (`workRgb`) và bội số của `32` (tối đa `960px`) cho ảnh đầu vào DBNet (`detRgb`), dùng nội suy **bicubic Keys (`a = -0.5`)** có khử răng cưa khớp PIL (giảm sai lệch tensor từ `0.2235` xuống `0.0078` so với resize mặc định của `package:image`).
   - Khử lưới ô ly và nhiễu nền bằng bộ lọc cửa sổ trượt tách biệt $O(W \times H)$ (`suppressGridAndNoise`, bán kính nền 24, bán kính dòng 35) và chuẩn hóa ImageNet NCHW (`[1, 3, detH, detW]`).
3. **Phát hiện dòng & cắt dòng dài**:
   - `ch_PP-OCRv4_det_infer.onnx` xuất bản đồ xác suất chữ.
   - `extractLineBoxes` trích xuất các hộp dòng và dùng `_suppressContainedBoxes` loại bỏ hộp nét kéo dài nằm lồng bên trong hộp dòng chính.
   - Khi `OCR_MAX_LINE_ASPECT` > 0 (mặc định `16`), `splitWideBoxes` cắt các hộp quá rộng tại vùng khoảng trống mực để tránh decoder VietOCR dừng sớm (`<eos>`) trên dòng dài. Các mảnh trong cùng hộp được nối bằng dấu cách, các dòng được nối bằng `\n`.
4. **Nhận dạng dòng (`FlutterVietOcrOnnxRuntime`)**:
   - `prepareLineTensor` đưa từng dòng về chiều cao chuẩn của VietOCR trên ảnh RGB gốc (chưa bị làm mờ/khử ô ly quá tay).
   - `vietocr_encoder_fp16.onnx` mã hóa đặc trưng ảnh; `vietocr_decoder_fp16.onnx` giải mã tự hồi quy (greedy, tối đa `128` bước).
   - `decodeTokenIds` tra từ điển `vietocr_vocab.txt` (`233` dòng) và lọc bỏ các token đặc biệt (`<pad>=0`, `<sos>=1`, `<mask>=3`), dừng tại `<eos>=2`.
5. **Fallback ML Kit**: Bất kỳ ngoại lệ hoặc quá thời gian nào ở bước tiền xử lý/DBNet/VietOCR đều được `VietOcrPhotoTextRecognizer` bắt lại, ghi log `[VietOcr] Falling back due to error` và chuyển sang `MlKitPhotoTextRecognizer` (`TextRecognitionScript.latin` + gom dòng theo tọa độ hàng `assembleLines`).

### 2. Luồng quét trực tiếp (`features/live_ocr/`)

1. `CameraLiveSource` mở camera sau ở mức `ResolutionPreset.medium`, `enableAudio: false`, định dạng `ImageFormatGroup.yuv420`.
2. Trên luồng preview, `CameraLiveSource` giới hạn tốc độ bằng `_minFrameGap` (`167 ms`, xấp xỉ **6 khung/giây**) rồi nén mặt phẳng sáng Y thành `LumaFrame` kích thước **32 × 32** (`1024` byte).
3. `FrameStabilityDetector` đo độ chênh trung bình từng pixel (thang `0–255`):
   - Khi có `3` khung liên tiếp chênh nhỏ hơn `6.0` (`stableThreshold`), máy được xem là đứng yên (`isStable = true`).
   - Sau khi chụp mốc, máy chỉ quét lại nếu khung hiện tại lệch khỏi mốc chụp hơn `12.0` (`changedThreshold`), hoặc người dùng bấm quét lại (`resume()`).
4. `LiveOcrController` ép khoảng cách tối thiểu giữa 2 lần quét là `1500 ms` (`minInterval`), chỉ giữ `_scanning = true` cho một lần quét tại một thời điểm, và tự tạm dừng sau `30 giây` (`idlePause`) nếu cảnh không đổi.
5. Khi `LiveScanPage` nhận ảnh chụp, nó chuyển qua cùng hàng đợi `SerializedPhotoTextRecognizer` dùng chung với chế độ chụp ảnh. Ảnh tạm chụp bởi `CameraLiveSource` được xóa theo cơ chế best-effort ở lần chụp tiếp theo hoặc khi `dispose()`.

### 3. Luồng sửa chính tả tiếng Việt realtime (`features/spelling/`)

1. `HandwritingOcrPage` lắng nghe thay đổi từ `SpellingTextEditingController` và đẩy vào `SpellingSessionController` với độ trễ **debounce `350 ms`**. Trong lúc người dùng gõ liên tiếp, các gợi ý hiện có được dịch chuyển chỉ số cục bộ (`_shiftSuggestionsOnEdit`) để tránh nhấp nháy gạch chân đỏ.
2. `HybridOfflineSpellingCorrector` chạy song song (`Future.wait`) hai nguồn trên chuỗi hiện tại:
   - **Nguồn Quy tắc (`VietnameseSpellingCorrector`)**: Regex biên từ Unicode `\p{L}\p{M}\p{N}` khớp các cụm từ sai phổ biến và giữ nguyên kiểu viết hoa từng từ lẫn khoảng trắng gốc.
   - **Nguồn AI (`OnnxSpellingCorrector`)**:
     - `VietnameseTokenizer` tách câu theo dấu kết câu (`.`, `!`, `?`, `;`), giới hạn `maxLen = 192` từ và `maxWordLen = 24` ký tự; chuẩn hóa **Unicode NFC** (`unorm_dart`), viết thường và chuẩn hóa vị trí dấu kiểu mới (`òa → oà`, `ùy → uỳ`...) để tra `word_vocab.json` & `char_vocab.json`.
     - Chạy suy luận `spelling_best_int8.onnx` lặp tối đa `2` vòng (`defaultIterations = 2`, ngưỡng xác suất lỗi `threshold = 0.55`). Kết quả được lưu vào **LRU Cache 128 mục**.
     - Khôi phục kiểu viết hoa theo từ gốc (`preserveCase`).
3. **Hợp nhất kết quả**: Tất cả gợi ý hợp lệ từ **Quy tắc** được ưu tiên giữ trước; gợi ý từ **AI** bị loại bỏ nếu khoảng `[start, end)` giao nhau với bất kỳ gợi ý Quy tắc nào hoặc nằm trong danh sách từ đã bỏ qua (`_ignoredWords`). Kết quả cuối cùng sắp xếp tăng dần theo `start`.

### 4. Luồng dịch trên thiết bị (`features/translation/`)

1. Công tắc *"Dịch sang tiếng Anh"* trên `OriginalOcrCard` và `LiveScanPage` chỉ hiển thị khi `translator != null`.
2. `TranslationSession` giữ trạng thái công tắc (mặc định tắt) và dùng bộ đếm `_requestId` để hủy bỏ kết quả của các yêu cầu dịch cũ khi văn bản thay đổi hoặc công tắc bị tắt.
3. `MlKitTextTranslator` dịch Việt → Anh (`kTranslationSourceLanguage` → `kTranslationTargetLanguage`), tự kiểm tra và tải đồng bộ (khóa dùng chung `_preparing`) hai mô hình ngôn ngữ ở lần bật đầu tiên qua `OnDeviceTranslatorModelManager`.
4. Kết quả trả về kiểu kín (`sealed class TranslationResult`) gồm đúng 3 trạng thái: `TranslationOk`, `TranslationNeedsModelDownload` (chưa tải được model, thường do thiếu mạng/Wi-Fi), và `TranslationFailed`.

---

## Cơ chế chịu lỗi, đồng thời & hiệu năng

### Bảng 3 lớp Fallback tự động

| Tầng | Thành phần chính | Khi gặp lỗi / timeout | Thành phần dự phòng |
| --- | --- | --- | --- |
| Thu nhận ảnh | `DocumentScannerPhotoSource` (`ScannerMode.base`) | Lỗi nền tảng (trừ người dùng bấm hủy) | `ImagePickerPhotoSource` (`ImageSource.camera`) |
| Nhận dạng OCR | `VietOcrPhotoTextRecognizer` (DBNet + VietOCR ONNX) | Lỗi load asset, lỗi runtime hoặc quá timeout | `MlKitPhotoTextRecognizer` (`TextRecognitionScript.latin`) |
| Sửa chính tả | `HybridOfflineSpellingCorrector` (Quy tắc + AI ONNX) | Lỗi load `spelling_best_int8.onnx` (kể cả file 0 byte) hoặc quá timeout | Khóa `_aiAvailable = false`, chỉ dùng `VietnameseSpellingCorrector` |

### Đồng thời & Cấu hình phiên ONNX

- **Tuần tự hóa phiên OCR (`SerializedPhotoTextRecognizer`)**: `HandwritingOcrPage` bọc `widget.recognizer` bằng hàng đợi FIFO. Nhờ đó, luồng chụp ảnh và luồng quét trực tiếp không bao giờ gọi `runDetector` hoặc `recognizeLine` song song trên cùng các `OrtSession`. Lưu ý: thoát màn quét giữa chừng không hủy ngay lệnh nhận dạng đang chạy mà để chạy nốt ở nền (bỏ kết quả), lần gọi tiếp theo sẽ đợi nó xong.
- **Tách tiền xử lý nặng khỏi UI thread**: Toàn bộ giải mã ảnh, resize bicubic và khử ô ly chạy trong `Isolate.run` (có cờ `useIsolate` tắt được trong unit test).
- **Cấu hình `OrtSessionOptions` an toàn trên ARM Android**: Cả `FlutterVietOcrOnnxRuntime` và `FlutterOnnxSpellingRuntime` đều ép chạy `OrtProvider.CPU`, `intraOpNumThreads: 2`, `interOpNumThreads: 1`, `useArena: true` và **`{'mlas.disable_kleidiai': '1'}`** để tránh lỗi treo/deadlock đã gặp trên nhân ARM KleidiAI.
- **Giới hạn thời gian (Timeout) mặc định**:

| Engine | Khởi tạo phiên | Mỗi lần suy luận | Tổng timeout tầng điều phối |
| --- | --- | --- | --- |
| `FlutterVietOcrOnnxRuntime` | `20 giây` (`sessionInitTimeout`) | `15 giây` (`inferenceTimeout`) | — |
| `FlutterOnnxSpellingRuntime` | `15 giây` (`sessionInitTimeout`) | `6 giây` (`inferenceTimeout`) | `20 giây` (`aiTimeout` ở `HybridOfflineSpellingCorrector`) |

---

## Quy ước tích hợp (Public Contracts)

Mọi giao diện dùng chung cho tích hợp nội bộ nhóm và nhúng vào dự án khác đều được xuất qua [`lib/handwriting_ocr.dart`](../lib/handwriting_ocr.dart). **Theo quy ước trong `AGENTS.md`, cần thống nhất trước với người phụ trách phần liên quan trước khi sửa chữ ký các kiểu dưới đây:**

| Kiểu / Interface | File nguồn | Hợp đồng hành vi bắt buộc |
| --- | --- | --- |
| `HandwritingOcrPage` | `lib/app/handwriting_app.dart` | Widget màn hình công khai. Không tạo `MaterialApp`; yêu cầu widget cha cung cấp `Theme` và `ScaffoldMessenger`. |
| `HandwritingOcrDependencies` | `lib/app/handwriting_ocr_dependencies.dart` | Gói phụ thuộc chuẩn; `.production()` dựng toàn bộ engine thật, đọc `OcrPipelineOptions.fromEnvironment()` và gắn `logOcrMetrics`. |
| `PhotoSource` | `lib/features/recognition/domain/photo_text_recognizer.dart` | `takePhoto()` trả đường dẫn ảnh tạm hoặc `null` nếu người dùng hủy; `recoverPhoto()` khôi phục ảnh sau khi Android hủy Activity. |
| `PhotoTextRecognizer` | `lib/features/recognition/domain/photo_text_recognizer.dart` | `recognize(String imagePath)` nhận đường dẫn ảnh và trả văn bản đã nối dòng. |
| `SerializedPhotoTextRecognizer` | `lib/features/recognition/data/serialized_photo_text_recognizer.dart` | Bọc `PhotoTextRecognizer` theo hàng đợi FIFO; lỗi ở lần gọi trước không làm hỏng các lần sau. |
| `LiveCameraSource` & `LumaFrame` | `lib/features/live_ocr/domain/live_camera_source.dart` | Phát khung `32 × 32` byte luma tối đa ~6 fps; `capture()` trả đường dẫn ảnh chụp. |
| `VietOcrOnnxRuntime` | `lib/features/recognition/data/vietocr_onnx_engine.dart` | Trừu tượng hóa bước `runDetector` và `recognizeLine` để thay thế/giả lập runtime ONNX trong test. |
| `OcrPipelineOptions` & `OcrTimingSnapshot` | `lib/features/recognition/data/` | Cấu hình `OCR_MAX_LINE_ASPECT` (`OCR_DESKEW`/`OCR_BEAM_WIDTH` giữ chỗ chưa nối runtime) và telemetry `[VietOcrMetrics]`. |
| `SpellingCorrector` & `SpellingSuggestion` | `lib/features/spelling/domain/spelling_corrector.dart` | `suggest(text)` trả danh sách gợi ý **không chồng lấn**, sắp xếp tăng dần theo `start`. `start` (gồm) và `end` (loại trừ) là **chỉ số UTF-16** của `String` Dart. |
| `TextTranslator` & `TranslationResult` | `lib/features/translation/domain/text_translator.dart` | Không ném ngoại lệ ra ngoài; mọi lỗi đóng gói thành `TranslationFailed` hoặc `TranslationNeedsModelDownload`. |

---

## Đo đạc, kiểm chứng & Mở rộng

- **Cách nhúng vào dự án khác**: Xem hướng dẫn 8 bước tại [README.md — Tích hợp vào dự án khác](../README.md#tích-hợp-vào-dự-án-khác).
- **Bộ đo OCR tự động**: `tools/benchmark_ocr.py` đánh giá CER/WER trên bộ tổng hợp `datasets/ocr_eval/synthetic_vi/` (sinh bằng `python tools/make_vi_coverage_set.py --font-dir C:\Windows\Fonts --seed 7`). Lưu ý kết quả trên ảnh tổng hợp chỉ là **proxy cơ học**, không thay cho CER chữ viết tay thật.
- **Số liệu hiện tại & hướng dẫn đo máy thật**: Xem [kết quả đo OCR](ocr-improvement/ket-qua.md) và [hướng dẫn bàn giao test máy thật](ocr-improvement/ban-giao-test-may-that.md).
- **Hướng mở rộng chính tả & OCR**:
  - Mở rộng bộ quy tắc cụm từ trong `VietnameseSpellingCorrector` hoặc tinh chỉnh ngưỡng `threshold` (`0.55`) dựa trên dữ liệu lỗi thật từ OCR.
  - Thu thập tối thiểu 30 ảnh chữ viết tay thật (đậm, thiếu sáng, nghiêng, nhiều kiểu chữ) theo [kế hoạch đồ án](ke-hoach.md) và quyết định có giữ mặc định `OCR_MAX_LINE_ASPECT=16` hay không sau thử nghiệm A/B.
