# Kiến trúc OCR ảnh và sửa chính tả

```text
Quét hoặc chụp → Ảnh chụp → Tiền xử lý và tách dòng → DBNet + VietOCR ONNX → Văn bản OCR gốc
                                  (ML Kit chỉ dùng khi có lỗi)
                                          ↓
                              Gợi ý theo cụm từ trong câu
                                          ↓
                              Duyệt, sửa tay và sao chép
```

| Thành phần | Vị trí | Phụ trách |
| --- | --- | --- |
| Chụp ảnh và đọc chữ từ ảnh | `lib/features/recognition/` | Thành viên 1 |
| Quy tắc ngữ cảnh và gợi ý chính tả | `lib/features/spelling/` | Thành viên 2 |
| Màn hình OCR và chỉnh sửa | `lib/app/` | Thành viên 1, thành viên 2 review |

## Giao diện tích hợp

- `PhotoSource.takePhoto` mở giao diện quét tài liệu (`DocumentScannerPhotoSource`, `ScannerMode.base`), trả đường dẫn ảnh tạm hoặc `null` khi người dùng hủy. Khi không dùng được, dự phòng là camera hệ thống qua `ImagePickerPhotoSource`. `recoverPhoto` khôi phục ảnh nếu Android tái tạo activity khi camera mở. Dịch vụ dùng `image_picker` cho đường dự phòng. [Hướng dẫn khôi phục dữ liệu của plugin](https://pub.dev/packages/image_picker#handling-mainactivity-destruction-on-android)
- `PhotoTextRecognizer.recognize` nhận đường dẫn ảnh và trả văn bản. Triển khai chính là `VietOcrPhotoTextRecognizer`, đi qua các bước: tiền xử lý ảnh (khử lưới ô ly, chạy trong isolate), phát hiện chữ bằng DBNet (`ch_PP-OCRv4_det_infer.onnx`), tách hộp dòng, tùy chọn cắt các hộp quá rộng tại khoảng trống mực (`OcrPipelineOptions.maxLineAspect`), rồi nhận dạng từng dòng bằng VietOCR ONNX (encoder và decoder). Các mảnh của một hộp bị cắt được nối bằng dấu cách, các dòng được nối bằng ký tự xuống dòng.
- Khi VietOCR gặp bất kỳ lỗi nào, `MlKitPhotoTextRecognizer` (ML Kit, `TextRecognitionScript.latin`) được dùng làm phương án dự phòng. ML Kit không chạy khi VietOCR hoạt động bình thường. Tiếng Việt nằm trong nhóm Latin được Google hỗ trợ. [Ngôn ngữ OCR của ML Kit](https://developers.google.com/ml-kit/vision/text-recognition/v2/languages?hl=vi)
- Cờ cấu hình OCR đọc bằng `--dart-define` trong `OcrPipelineOptions.fromEnvironment()`: `OCR_MAX_LINE_ASPECT` (mặc định 16, `0` tắt) có tác dụng trong ứng dụng. `OCR_DESKEW` và `OCR_BEAM_WIDTH` chưa có tác dụng, vì cổng đo không đạt và chưa được nối vào runtime. Xem [kết quả đo OCR](../docs/ocr-improvement/ket-qua.md). Chưa kiểm chứng trên điện thoại thật.
- `SpellingCorrector.suggest` nhận văn bản đang chỉnh sửa. Mỗi gợi ý chỉ định vùng cần thay bằng cặp chỉ số UTF-16 theo quy ước `String` của Dart, gồm `start` và loại trừ `end`. Các vùng gợi ý được sắp xếp theo vị trí và không chồng nhau. Màn hình tính lại gợi ý sau khi áp dụng.
- Bộ chính tả dùng quy tắc cụm từ viết bằng Dart. Một gợi ý có thể sửa nhiều tiếng trong cùng cụm, giữ khoảng trắng và kiểu viết hoa nhất quán. Ví dụ, quy tắc “học xinh” đề xuất “học sinh”, còn từ “xinh” trong “rất xinh” được giữ nguyên.
- Ứng dụng giữ bản OCR gốc để đối chiếu. Ảnh được xử lý trên thiết bị và lưu tạm bởi plugin camera. Widget test dùng camera và OCR giả để kiểm tra luồng, còn thử nghiệm trên Android kiểm tra chất lượng OCR thật.

## Quét trực tiếp, dịch và màn OCR công khai

- `features/live_ocr/`: `FrameStabilityDetector` (`application/frame_stability_detector.dart`) đếm các khung liên tiếp có độ chênh nhỏ để coi là ổn định. `LiveOcrController` (`application/live_ocr_controller.dart`) chỉ chạy một lần chụp và nhận dạng mỗi lúc trong một controller, nhờ cờ `_scanning`. Giữa các điểm gọi, `HandwritingOcrPage` bọc `PhotoTextRecognizer` bằng `SerializedPhotoTextRecognizer` (`features/recognition/data/serialized_photo_text_recognizer.dart`): mọi lần `recognize` của màn, cả chụp ảnh lẫn quét trực tiếp, xếp hàng FIFO và chỉ bắt đầu khi lần trước đã xong (thành công hoặc lỗi), nên không có hai lần nhận dạng chạy song song trên cùng phiên VietOCR. Rời màn quét không hủy lần nhận dạng đang chạy: nó chạy nốt ở nền, kết quả bị bỏ, và lần chụp hoặc quét sau phải chờ nó xong (xem mục "Các vấn đề đã biết" trong [hướng dẫn bàn giao](ocr-improvement/ban-giao-test-may-that.md)). `LiveScanPage` (`presentation/live_scan_page.dart`) hiển thị khung camera, và `CameraLiveSource` (`data/camera_live_source.dart`) bọc plugin `camera`. Chưa kiểm chứng trên điện thoại thật.
- `features/translation/`: `TextTranslator` (`domain/text_translator.dart`) trả `TranslationResult`, gồm `TranslationOk`, `TranslationNeedsModelDownload` và `TranslationFailed`. `MlKitTextTranslator` dịch trên máy qua ML Kit. `TranslationSession` (`application/translation_session.dart`) giữ trạng thái công tắc, mặc định tắt.
- `HandwritingOcrPage` (`app/handwriting_app.dart`) là màn OCR công khai. Màn nhận `PhotoSource`, `PhotoTextRecognizer`, `SpellingCorrector` và `TextTranslator` tùy chọn. `HandwritingOcrDependencies.production()` (`app/handwriting_ocr_dependencies.dart`) dựng bộ phụ thuộc thật. Mọi thứ đi qua barrel `lib/handwriting_ocr.dart`.
- Chọn chế độ chụp: `app/widgets/capture_mode_sheet.dart` cho chọn "Chụp ảnh" hoặc "Quét trực tiếp" trước khi chạy.
- `app/widgets/original_ocr_card.dart` hiển thị ảnh chụp thu nhỏ cạnh văn bản OCR gốc, và có công tắc dịch khi có `translator`.
- Cách đưa màn này vào app khác: [Tích hợp vào dự án khác](../README.md#tích-hợp-vào-dự-án-khác).

## Mở rộng và đánh giá

- Ưu tiên thử ảnh nét đậm, có ánh sáng đều, góc chụp thẳng. Thu thập thêm ảnh thiếu sáng, ảnh nghiêng và nhiều kiểu nét để biết trường hợp nào cần chụp lại. [Yêu cầu chất lượng ảnh của ML Kit](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)
- Bộ đo OCR: `tools/benchmark_ocr.py` tính CER/WER theo nhóm điều kiện trên bộ tổng hợp `datasets/ocr_eval/synthetic_vi/`. Thư mục này được git bỏ qua và sinh lại bằng `python tools/make_vi_coverage_set.py --font-dir C:\Windows\Fonts --seed 7`. Số liệu này chỉ là proxy, không thay cho CER chữ viết tay thật. Quy trình đo trên điện thoại: [hướng dẫn bàn giao](../docs/ocr-improvement/ban-giao-test-may-that.md).
- Bổ sung quy tắc hoặc cách xếp hạng ứng viên dựa trên các tiếng lân cận. Đo cả gợi ý đúng và gợi ý sai, đặc biệt với câu đã đúng và tên riêng.
