# Nhật ký quyết định thiết kế (ADR)

Tài liệu này ghi lại các quyết định kiến trúc quan trọng đã hình thành trong quá trình xây dựng hệ thống OCR chữ viết tay tiếng Việt, sửa chính tả offline và tách mô-đun để tích hợp vào ứng dụng khác.

Quay lại [Tổng quan kiến trúc & Quy ước tích hợp](../kien-truc.md) hoặc xem [Công nghệ, công cụ & thư viện](cong-nghe-va-thu-vien.md).

---

## ADR-01: Tích hợp vào dự án khác bằng sao chép mã nguồn thay vì `path:` dependency

- **Trạng thái:** Đã chấp nhận.
- **Bối cảnh:** Dự án cần được nhúng vào các ứng dụng Flutter Android khác. Các engine ONNX (`FlutterVietOcrOnnxRuntime`, `FlutterOnnxSpellingRuntime`) nạp mô hình bằng đường dẫn cố định `assets/models/...` thông qua `rootBundle.loadString` và `createSessionFromAsset`.
- **Quyết định:** Hỗ trợ duy nhất phương thức sao chép thư mục mã nguồn (`lib/handwriting_ocr.dart`, `lib/app/`, `lib/features/...`) và đặt 7 file asset trực tiếp dưới `assets/models/` của app đích (hướng dẫn trong [README.md](../../README.md#tích-hợp-vào-dự-án-khác)).
- **Phương án đã loại:** Nhúng repo qua `path:` dependency trong `pubspec.yaml`. Khi kiểm chứng bằng `flutter build bundle`, Flutter đóng gói asset của package dưới tiền tố `packages/nhandienchuviettay/assets/...` và không tồn tại khóa `assets/models/...` ở gốc bundle.
- **Hệ quả & Rủi ro:**
  - *Tích cực:* Không phát sinh lỗi thiếu asset lúc runtime; app đích tự chủ chỉnh sửa UI hoặc tắt bớt tính năng.
  - *Đánh đổi:* Khi cập nhật phiên bản mới, người tích hợp phải đồng bộ lại các file Dart đã sao chép.

---

## ADR-02: Pipeline OCR 2 giai đoạn offline (DBNet + VietOCR ONNX FP16) kèm fallback ML Kit Latin

- **Trạng thái:** Đã chấp nhận (chưa kiểm chứng CER trên bộ ảnh viết tay điện thoại thật).
- **Bối cảnh:** Chữ viết tay tiếng Việt có hệ thống dấu phụ và dấu thanh dày đặc trên nền vở ô ly. Dùng trực tiếp ML Kit Text Recognition (`latin`) dễ mất/nhầm dấu, trong khi dùng Cloud Vision API không đáp ứng yêu cầu chạy offline.
- **Quyết định:** Dựng pipeline 2 giai đoạn offline: tiền xử lý khử ô ly $O(W \times H)$ + resize bicubic Keys (`a = -0.5`) trong `Isolate.run` → `PP-OCRv4 DBNet` phát hiện hộp dòng → `VietOCR ONNX FP16` nhận dạng chuỗi. Khi xảy ra bất kỳ lỗi hoặc quá timeout nào, `VietOcrPhotoTextRecognizer` tự động lùi về `MlKitPhotoTextRecognizer` (`latin` + `assembleLines`).
- **Phương án đã loại:**
  - Chỉ dùng ML Kit Latin (chất lượng dấu tiếng Việt trên chữ viết tay kém hơn).
  - Gọi API OCR đám mây (phụ thuộc mạng, tốn chi phí, vi phạm mục tiêu offline).
  - Chỉ dùng VietOCR không fallback (dễ chết tính năng nếu máy yếu khởi động nguội quá 20 giây hoặc lỗi asset).
- **Hệ quả & Rủi ro:**
  - *Tích cực:* Hoạt động hoàn toàn offline, vẫn có kết quả dự phòng nếu ONNX lỗi.
  - *Đánh đổi:* APK tăng ~81 MB cho model OCR; khi rơi về ML Kit do quá timeout hiện chỉ ghi log `[VietOcr] Falling back due to error`, chưa hiện thông báo riêng trên UI.

---

## ADR-03: Bật mặc định cắt dòng dài (`OCR_MAX_LINE_ASPECT=16`), giữ tắt Deskew và Beam Search

- **Trạng thái:** Đã chấp nhận tạm thời trên bộ đo tổng hợp (chờ Thành viên 1 xác nhận sau A/B trên điện thoại thật).
- **Bối cảnh:** Khi đo trên bộ tổng hợp `synthetic_vi` (165 mẫu), decoder VietOCR thường dừng sớm (`<eos>`) trên các dòng dài (`long_line`, 90–137 ký tự), làm Micro-CER nhóm này lên tới `47.54%`. Nhóm thử nghiệm 3 cải tiến qua cổng benchmark trước khi đưa vào Dart: cắt dòng dài tại khoảng trống mực, chống nghiêng (`deskew`), và beam search (`beamWidth = 3`).
- **Quyết định:**
  - **Bật mặc định** `OCR_MAX_LINE_ASPECT = 16` (có thể tắt bằng `--dart-define=OCR_MAX_LINE_ASPECT=0`).
  - **Giữ tắt và chưa nối runtime** hai cờ `OCR_DESKEW` và `OCR_BEAM_WIDTH`.
- **Bằng chứng thực nghiệm:**
  - Cắt dòng dài giảm Micro-CER `long_line` từ `47.54%` xuống `24.11%` (8 mẫu), giữ nguyên `paired` `1.89%` (144 mẫu).
  - Deskew cải thiện `tilt_5` (`3.38% → 1.19%`) nhưng làm tệ `tilt_2` (`0.18% → 1.28%`, tăng `1.10` điểm %, vượt ngưỡng cho phép `0.5`).
  - Beam search (`beam3`) chỉ giảm CER `0.12` điểm % (`4.50% → 4.38%`) nhưng thời gian giải mã chậm gấp **`3.46` lần**.
- **Hệ quả & Rủi ro:** Nếu thử nghiệm A/B trên chữ viết tay thật cho thấy cắt dòng aspect `16` cắt nhầm từ, có thể tắt ngay qua `--dart-define` hoặc đổi mặc định trong `OcrPipelineOptions`.

---

## ADR-04: Ép ONNX Runtime chạy CPU, tắt KleidiAI và tuần tự hóa OCR qua hàng đợi FIFO

- **Trạng thái:** Đã chấp nhận.
- **Bối cảnh:** Trong giai đoạn `OCR-04`, ứng dụng gặp hiện tượng treo vô hạn ở trạng thái `"Đang kiểm tra"` khi chạy ONNX Runtime trên thiết bị ARM. Đồng thời, khi bổ sung chế độ quét trực tiếp (`OCR-08`), người dùng có thể kích hoạt cả chụp ảnh và quét trực tiếp gần nhau.
- **Quyết định:**
  1. Cấu hình `OrtSessionOptions` thống nhất cho cả OCR và Chính tả: `providers: [OrtProvider.CPU]`, `intraOpNumThreads: 2`, `interOpNumThreads: 1`, `useArena: true`, `sessionConfigs: {'mlas.disable_kleidiai': '1'}`.
  2. Gắn timeout cho mọi phiên (`OCR`: init 20s, infer 15s; `Spelling`: init 15s, infer 6s, hybrid 20s).
  3. Bọc `PhotoTextRecognizer` trong `HandwritingOcrPage` bằng `SerializedPhotoTextRecognizer` (hàng đợi FIFO).
- **Phương án đã loại:** Dùng execution provider mặc định hoặc tạo nhiều phiên `OrtSession` song song cho từng màn.
- **Hệ quả & Rủi ro:**
  - *Tích cực:* Loại bỏ lỗi deadlock KleidiAI và tránh tranh chấp bộ nhớ/trạng thái phiên ONNX.
  - *Đánh đổi:* Khi rời màn quét trực tiếp lúc đang nhận dạng, tác vụ đang chạy không bị hủy ngay mà chạy nốt ở nền (bỏ kết quả), khiến lần quét/chụp ngay sau đó phải chờ hàng đợi trống.

---

## ADR-05: Bộ sửa chính tả lai (AI ONNX INT8 + Quy tắc cụm từ Dart) dùng offset UTF-16

- **Trạng thái:** Đã chấp nhận.
- **Bối cảnh:** Sửa chính tả tiếng Việt trên chữ OCR vừa cần hiểu ngữ cảnh (như *"học xinh"* vs *"rất xinh"*), vừa phải giữ nguyên định dạng dấu câu, khoảng trắng và kiểu viết hoa trên `TextField` Flutter (vốn đánh chỉ số bằng UTF-16). Ngoài ra, file `spelling_best_int8.onnx` (~30.6 MB) không được commit vào git.
- **Quyết định:**
  1. `HybridOfflineSpellingCorrector` chạy song song `VietnameseSpellingCorrector` (quy tắc cụm từ Dart) và `OnnxSpellingCorrector` (`HierarchicalSC` lượng tử hóa INT8, tối đa 2 vòng lặp, ngưỡng `0.55`, LRU Cache 128 mục). Quy tắc luôn được ưu tiên nếu vùng `[start, end)` chồng lấn với gợi ý AI.
  2. Chuẩn hợp đồng `SpellingSuggestion` theo cặp chỉ số UTF-16 `[start, end)` không chồng lấn, sắp xếp tăng dần.
  3. Khi model AI lỗi nạp (bao gồm trường hợp dùng file 0 byte giữ chỗ) hoặc quá `20 giây`, `_aiAvailable` chuyển thành `false` và hệ thống chạy tiếp hoàn toàn bằng quy tắc.
- **Phương án đã loại:** Chỉ dùng AI ONNX (mất khả năng chạy khi thiếu model hoặc gặp lỗi đặc thù chưa có trong tập train), hoặc chỉ dùng regex quy tắc (không xử lý được ngữ cảnh mở).
- **Hệ quả & Rủi ro:** An toàn khi tích hợp ngay cả khi chưa có model `.onnx` chính tả; nhược điểm là lần kiểm tra đầu tiên khi dùng file 0 byte phải chờ lỗi nạp AI xong mới trả về gợi ý.

---

## ADR-06: Quét trực tiếp kích hoạt theo độ đứng yên 32×32 luma ở ~6 fps

- **Trạng thái:** Đã chấp nhận (chưa kiểm chứng hiệu năng trên điện thoại thật).
- **Bối cảnh:** Chạy pipeline DBNet + VietOCR (~0.5–1.2 giây/ảnh) liên tục trên mọi khung preview camera sẽ gây nóng máy, giật UI và tràn hàng đợi OCR.
- **Quyết định:** `CameraLiveSource` trích mặt phẳng sáng Y từ luồng YUV420, giới hạn tần suất còn tối đa ~6 fps (`_minFrameGap = 167 ms`) và thu nhỏ thành `LumaFrame` **32 × 32** byte. `FrameStabilityDetector` chỉ kích hoạt chụp tĩnh và gọi OCR khi có `3` khung liên tiếp chênh trung bình `< 6.0` và cảnh hiện tại lệch khỏi mốc chụp gần nhất `> 12.0`, với khoảng nghỉ tối thiểu `1500 ms` giữa hai lần quét và tự tạm dừng sau `30 giây` đứng yên.
- **Phương án đã loại:** Gửi thẳng ảnh JPEG/RGB định kỳ mỗi giây cho DBNet kiểm tra.
- **Hệ quả & Rủi ro:**
  - *Tích cực:* Thuật toán phát hiện ổn định viết bằng Dart thuần, tách khỏi plugin `camera` nên dễ test đơn vị.
  - *Đánh đổi:* Plugin `camera` vẫn đẩy toàn bộ khung preview từ native sang Dart trước khi bộ giới hạn 6 fps bỏ bớt, có thể gây giật trên thiết bị cấu hình thấp.

---

## ADR-07: Tách `HandwritingOcrPage` khỏi `MaterialApp` và xuất qua barrel `lib/handwriting_ocr.dart`

- **Trạng thái:** Đã chấp nhận.
- **Bối cảnh:** Ban đầu ứng dụng khởi chạy trực tiếp `HandwritingApp` (bên trong có `MaterialApp`), gây khó khăn khi app khác muốn `Navigator.push` màn hình OCR vào luồng điều hướng sẵn có.
- **Quyết định:** Tách màn hình công khai `HandwritingOcrPage` (chỉ dựng `Scaffold`, đọc `Theme` và `ScaffoldMessenger` từ cây widget cha), gom khởi tạo phụ thuộc thật vào `HandwritingOcrDependencies.production()` và xuất toàn bộ public API qua duy nhất file [`lib/handwriting_ocr.dart`](../../lib/handwriting_ocr.dart). Dùng Constructor DI thuần thay vì ép app đích cài thêm Riverpod/BLoC.
- **Phương án đã loại:** Bắt buộc app tích hợp dùng chung `HandwritingApp` hoặc phụ thuộc gói quản lý state bên thứ ba.
- **Hệ quả & Rủi ro:** Dễ nhúng vào bất kỳ kiến trúc Flutter nào và dễ viết test giả lập (`FakeOcrRoute`). Người tích hợp chỉ cần lưu ý khởi tạo `HandwritingOcrDependencies.production()` một lần trong `State` (không gọi trong `build()`).
