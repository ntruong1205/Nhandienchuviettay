# Bàn giao công việc nhóm

Mỗi thành viên thêm một dòng vào phần của mình sau khi có thay đổi cần bàn giao. Ghi rõ phần đã làm, đường dẫn file đã sửa và ít nhất một nhánh, commit hoặc PR để người còn lại mở được thay đổi. Đặt cập nhật mới nhất lên trên và giữ lại các dòng cũ để tra cứu.

Dùng mã việc và trạng thái từ [bảng công việc](../tasks.md). Ở cột kiểm thử, ghi lệnh hoặc thao tác đã chạy và kết quả thực tế. Khi thay đổi liên quan đến ML Kit, ghi thêm thiết bị hoặc máy ảo Android đã thử. Nếu chưa chạy, ghi `Chưa chạy`. Với phần bàn giao dài, dùng [mẫu chi tiết](mau.md) rồi dẫn vào dòng tương ứng.

## Thành viên 1 · Camera và OCR chữ viết tay

| Ngày | Mã việc và trạng thái | Đã làm và file đã sửa | Nhánh, PR hoặc commit | Kiểm thử | Việc tiếp theo hoặc vướng mắc |
| --- | --- | --- | --- | --- | --- |
| | | Chưa có cập nhật | | | |

## Thành viên 2 · Chính tả trong câu

| Ngày | Mã việc và trạng thái | Đã làm và file đã sửa | Nhánh, PR hoặc commit | Kiểm thử | Việc tiếp theo hoặc vướng mắc |
| --- | --- | --- | --- | --- | --- |
| | | Chưa có cập nhật | | | |

## Công việc chung

| Ngày | Mã việc và trạng thái | Đã làm và file đã sửa | Nhánh, PR hoặc commit | Kiểm thử | Việc tiếp theo hoặc vướng mắc |
| --- | --- | --- | --- | --- | --- |
| 06/12/2026 | SP-05 · Chờ review | Hoàn thiện frontend Material 3: `lib/app/theme/app_theme.dart` (`SpellingThemeColors`, `height: 1.65`), `lib/app/widgets/status_pill.dart`, `scan_action_card.dart`, `active_suggestion_bar.dart` (tự cuộn trên bàn phím màn hình nhỏ `360×640`), `notice_banner.dart`, `original_ocr_card.dart`, cập nhật `spelling_text_editing_controller.dart` và `handwriting_app.dart` (tách `_ocrBusy` khỏi kiểm tra nền, phân biệt icon lỗi/thành công, khóa nút thanh gợi ý khi OCR đang bận); bổ sung test tại `test/app/`. | `feat/sp-05-offline-ai-realtime-frontend` (`3cea692..54a0adb`) | `dart format --output=none --set-exit-if-changed lib test` đạt (0 đổi); `flutter analyze --no-pub` đạt (0 cảnh báo); `flutter test --no-pub` đạt 46/46. Chưa kiểm tra trực quan và bộ gõ Telex/VNI trên điện thoại Android thật (chưa có thiết bị kết nối USB). | Chạy `flutter run` trên thiết bị Android thật để kiểm tra hiển thị dấu nặng dưới gạch chân lượn sóng đỏ, bộ gõ Telex/VNI và thao tác chạm khi mở bàn phím. |
| 05/12/2026 | SP-04 · Chờ review | Triển khai backend offline & realtime: script export INT8 ONNX `tools/export_spelling_onnx.py` + `tools/test_export_spelling_onnx.py` (30.61 MB `spelling_best_int8.onnx` + `word_vocab.json`, `char_vocab.json`); tokenizer UTF-16 `lib/features/spelling/data/vietnamese_tokenizer.dart`; engine ONNX & LRU cache `onnx_spelling_engine.dart`, `onnx_spelling_corrector.dart`; bộ kết hợp fallback & ignore `hybrid_offline_spelling_corrector.dart`; `DocumentScannerPhotoSource` (`google_mlkit_document_scanner`) + tái sử dụng `MlKitPhotoTextRecognizer`; `SpellingSessionController`, `SpellingTextEditingController`, nối `HandwritingApp` và `main.dart`; bổ sung test trong `test/features/`, `test/app/`, `test/widget_test.dart`, `README.md`. | `feat/sp-04-offline-ai-realtime-backend` (`fe65734..f728df2`) | `dart format --output=none --set-exit-if-changed lib test` đạt (0 đổi); `flutter analyze` đạt (0 cảnh báo); `flutter test` đạt 30/30; Python `test_export_spelling_onnx.py` đạt 1/1 (30.61 MB INT8, max_prob_diff=0.0001, 9.40 ms/sent trên CPU); `flutter build apk --debug --split-per-abi` đạt (`app-arm64-v8a-debug.apk` 142.21 MB). `assembleRelease` thất bại ở bước R8 do thiếu rule `-dontwarn` cho tùy chọn CJK/Devanagari của `google_mlkit_text_recognition`. Chưa chạy trên điện thoại Android thật (chưa kết nối thiết bị qua ADB). | Chạy thử camera/ML Kit/ONNX trên thiết bị Android thật có camera; cấu hình Git LFS cho `assets/models/spelling_best_int8.onnx` (hoặc chạy `python tools/export_spelling_onnx.py` sau khi clone) và bổ sung ProGuard `-dontwarn com.google.mlkit.vision.text.**` nếu build release bật R8. |
| 05/12/2026 | SP-03 · Xong | Rà repo `vietnamese_spell_correction` tại `6fda1cf`, đối chiếu `correct.py`, `pipeline.py`, `serve.py`, checkpoint và giấy phép với `SpellingCorrector` của app. Ghi kết quả tại `coordination/handoffs/HANDOVER.md` và `coordination/tasks.md`. | `feat/sp-03-danh-gia-vietnamese-spell` | Ca giả lập xác nhận bước ghép câu có thể đổi chữ hoa, khoảng trắng, xuống dòng và khoảng cách trước dấu câu. Chưa chạy suy luận mô hình. Định dạng Dart, phân tích và 6 bài kiểm thử app đều đạt. | Dùng repo làm đối chứng khi đánh giá dữ liệu OCR. Với Dart thuần, phát triển bộ gợi ý trên giao diện hiện có. Chuyển đổi mô hình để chạy offline qua plugin native vẫn cần thử nghiệm riêng. |
| 04/12/2026 | OCR-01 · Chờ review | Chuyển từ canvas và dịch sang camera, OCR ảnh tiếng Việt và gợi ý chính tả bằng Dart. Cập nhật `lib/app/`, `lib/features/`, `pubspec.yaml`, kế hoạch, kiến trúc và bộ kiểm thử. | `feat/ocr-01-camera-ocr` | Định dạng Dart và phân tích đạt. 6 kiểm thử đạt. APK debug đóng gói và kiểm tra metadata với thiết lập tạm giữ ký hiệu native do NDK cục bộ thiếu `llvm-strip`. Chưa thử trên camera Android thật. | Thành viên 1 thử ảnh giấy thật và đo CER. Thành viên 2 mở rộng quy tắc chính tả và đo gợi ý sai. |
| 04/12/2026 | COORD-01 · Chờ review | Tạo nhật ký `coordination/handoffs/HANDOVER.md`, dẫn từ `coordination/README.md`, thêm yêu cầu cập nhật bàn giao trong `AGENTS.md` và ghi trạng thái tại `coordination/tasks.md`. | `feat/coord-01-handover` | Đạt `dart format`, `flutter analyze` và `flutter test`. | Review hướng dẫn và mục bàn giao chung. |

## Mốc khởi tạo trước khi đổi đề tài · 04/12/2026

- Nhánh `main` đã có khung Flutter Android, màn hình khởi động, giao diện Dart cho nhận diện, chính tả và dịch, cùng kế hoạch hai thành viên. [Commit khởi tạo `9da965e`](https://github.com/ntruong1205/Nhandienchuviettay/commit/9da965e5ccdbcdabb3448f0481994cdaae737f66)
- Cấu hình Android đã xử lý lỗi cache Kotlin khi project và cache Pub nằm trên hai ổ Windows khác nhau. [Commit `942dfda`](https://github.com/ntruong1205/Nhandienchuviettay/commit/942dfda808999098df6288d9a87d5a6de6260a9b)
- Kiểm tra phiên bản khởi tạo khi lập file bàn giao. `dart format`, `flutter analyze` và `flutter test` đều đạt.
