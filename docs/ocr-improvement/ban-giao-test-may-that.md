# OCR-07: hướng dẫn đo trên điện thoại thật

**Trạng thái: Chờ review. Chưa kiểm chứng trên điện thoại thật.**

Tài liệu này dành cho người có điện thoại Android thật để đo OCR-07. Mọi số liệu đo trước đó (xem [ket-qua.md](ket-qua.md)) đều là chữ in tổng hợp hoặc ba ảnh chữ in trên máy ảo. Không có số liệu nào đo trên chữ viết tay thật trên điện thoại.

Nhánh: `feat/ocr-07-cai-thien-nhan-dien`. Phạm vi commit OCR-07 xem bằng `git log f605e41..HEAD` (commit gốc của nhánh là `f605e41`). Dòng bàn giao tương ứng nằm trong [nhật ký bàn giao](../../coordination/handoffs/HANDOVER.md), mục Công việc chung, và ghi cùng cách xác định phạm vi này.

## Tóm tắt những gì cần biết trước khi đo

- **Chỉ một cờ cần thử trên điện thoại: `OCR_MAX_LINE_ASPECT`.** Mặc định là `16` (bật cắt dòng tại khoảng trống mực). Đặt `0` để tắt. Đặt `12` để thử một ngưỡng khác.
- **Không cần thử `OCR_DESKEW` và `OCR_BEAM_WIDTH`.** Cả hai không qua cổng đo và không có tác dụng trong ứng dụng: chống nghiêng chưa được port sang Dart, còn beam search chưa được nối vào runtime. Đặt hai cờ này không thay đổi kết quả trên điện thoại.
- **Kết quả đo trên bộ tổng hợp:** cắt dòng giảm CER nhóm dòng dài từ 47.54% xuống 24.11% (8 ảnh) và giữ nguyên nhóm paired 1.89% (144 ảnh). Đây là bằng chứng duy nhất, và nó không đo trên chữ viết tay. Quyết định bật mặc định chưa được kiểm chứng trên điện thoại.
- **Điểm yếu đã biết:** decoder đôi khi dừng sớm (`<eos>`). Ví dụ ảnh `clear` đọc thành "...và ô" và mất "đi học sớm.". Nguyên nhân chưa xác định. Lỗi này xuất hiện cả trên desktop lẫn máy ảo, nên không phải lỗi của Dart.
- **Rủi ro thời gian chờ (hai mức):** mỗi phiên ONNX (det, enc, dec) được tạo với thời gian chờ 20 giây, và mỗi lần suy luận (encoder, từng bước decoder) có thời gian chờ 15 giây. Bất kỳ lỗi nào, kể cả quá giờ, đều khiến ứng dụng chuyển sang ML Kit mà **không báo lỗi cho người dùng**. Vì vậy một lần chuyển sang ML Kit có thể đến từ suy luận, không chỉ từ khởi tạo phiên. Dấu hiệu duy nhất là dòng log `[VietOcr] Falling back due to error`. Cách phân biệt hai nguyên nhân: xem mục (e).
- **Bản release in dòng `[VietOcrMetrics]`:** từ commit `e9ebcf5`, bản release cũng in dòng này (thời gian, số đếm, cờ `fallback`, và `err=` khi có lỗi). `err=` có thể chứa đường dẫn ảnh cục bộ. Dòng này không chứa văn bản nhận dạng. Điều này chấp nhận được trong giai đoạn đo, nhưng cần xem lại trước khi phát hành công khai.
- **Chi phí đã biết:** ba ảnh fixture trong `test/fixtures/ocr/` (khoảng 129 KB) được khai báo là asset, nên có trong mọi bản build, kể cả bản release.

## (a) Chuẩn bị

1. **Model OCR.** Từ thư mục gốc repo:
   ```bash
   python tools/setup_ocr_models.py                 # dùng thư mục vietocr_htr_v2/export/ cục bộ
   # hoặc, nếu không có thư mục đó:
   python tools/setup_ocr_models.py --source baseline   # tải từ HuggingFace, khoảng 80 MB
   ```
   Các file `.onnx` không được commit. Bước tạo model chính tả và các bước khác làm theo [README](../../README.md).

2. **Cài ứng dụng với cờ cần thử.** Cờ `--dart-define` được đọc lúc biên dịch. Đổi cờ phải chạy lại đầy đủ (không chỉ hot reload):
   ```bash
   # Cấu hình A: bật cắt dòng (mặc định)
   flutter run --dart-define=OCR_MAX_LINE_ASPECT=16

   # Cấu hình B: tắt cắt dòng
   flutter run --dart-define=OCR_MAX_LINE_ASPECT=0

   # Cấu hình C (tùy chọn): ngưỡng 12
   flutter run --dart-define=OCR_MAX_LINE_ASPECT=12
   ```
   **Cảnh báo về build (đã kiểm tra trên máy này):** `flutter build apk --release --split-per-abi` và `flutter build apk --debug --split-per-abi` **đều lỗi** với thông báo Android Gradle Plugin 9.1.0 thấp hơn 9.1.1 mà Flutter 3.50.1 yêu cầu (khai báo ở `android/settings.gradle.kts`). Trạng thái: **build lỗi (AGP 9.1.0 < 9.1.1), chưa có APK chính thức.** Lỗi có sẵn trên nhánh, `android/` không đổi.

   Chỉ để chẩn đoán, không phải cách sửa: thêm `--android-skip-build-dependency-validation` thì build được ba ABI (debug và release). APK release này ký bằng khóa debug, nên chỉ dùng để thử nghiệm.
   ```bash
   flutter build apk --release --split-per-abi --android-skip-build-dependency-validation --dart-define=OCR_MAX_LINE_ASPECT=16
   adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
   ```
   Đường cài thường dùng trên điện thoại là `flutter run` hoặc `flutter install` khi điện thoại nối USB. **Chưa kiểm chứng** trên toolchain này. `flutter run` đi qua cùng bước Gradle nên có thể gặp cùng lỗi AGP. Nếu gặp, dùng cách chẩn đoán ở trên hoặc chờ nhóm quyết định nâng AGP hay ghim phiên bản Flutter.

   Nhóm cần quyết định: nâng AGP lên ít nhất 9.1.1, hoặc ghim phiên bản Flutter phù hợp. Cho đến khi đó, không coi việc build bằng cờ bỏ kiểm tra là bản chính thức đã kiểm thử.

   Bản release không hot reload. Dùng nó để đo khởi động nguội giống người dùng thật.

3. **Ghi thiết bị.** Điền bảng thiết bị ở mục (f) trước khi đo.

## (b) Bảng A/B: chỉ cờ `OCR_MAX_LINE_ASPECT`

Mỗi ảnh được chụp một lần và dùng cho cả hai cấu hình. Chụp cùng ảnh, cùng ánh sáng, cùng khoảng cách, rồi chạy lần lượt cấu hình A (16) và B (0), có thể thêm C (12). Không chụp lại giữa các lần đo.

| Nhóm ca | Mô tả ca | Số ảnh tối thiểu |
| --- | --- | ---: |
| `tilt` | Điện thoại nghiêng tự nhiên khoảng 3 đến 8 độ so với trang giấy | 3 |
| `long_line` | Hai câu nối liền thành một dòng, từ 90 ký tự trở lên (dùng các câu trong `phieu-viet-tay.md`) | 3 |
| `dim` | Thiếu sáng, không dùng đèn flash | 3 |
| `grid` | Viết trên vở ô ly, chụp cả đường kẻ ô | 3 |
| `accented_caps` | Chữ hoa có dấu, ví dụ các câu ở mục 25-29 của `phieu-viet-tay.md` | 3 |

Bảng ghi kết quả theo từng ảnh:

| Ảnh | Nhóm | Thiết bị | Nhãn đúng (ground truth) | Cấu hình 16: app đọc | CER 16 (%) | Cấu hình 0: app đọc | CER 0 (%) | Đánh giá chủ quan 16 (1 tệ, 5 tốt) | Đánh giá chủ quan 0 (1 tệ, 5 tốt) | Ghi chú |
| --- | --- | --- | --- | --- | ---: | --- | ---: | ---: | ---: | --- |
| | | | | | | | | | | |

Tính CER tay cho từng ảnh bằng hàm trong `tools/ocr_metrics.py` (cùng chuẩn hóa với benchmark):

```bash
python -c "import sys; sys.path.insert(0, 'tools'); import ocr_metrics as m; print(m.compute_cer('NHÃN ĐÚNG', 'APP ĐỌC')[0] * 100)"
```

Bảng tóm tắt theo nhóm:

| Nhóm ca | Số ảnh | CER TB cấu hình 16 (%) | CER TB cấu hình 0 (%) | Chênh lệch (điểm %) | Kết luận |
| --- | ---: | ---: | ---: | ---: | --- |
| `tilt` | | | | | |
| `long_line` | | | | | |
| `dim` | | | | | |
| `grid` | | | | | |
| `accented_caps` | | | | | |

Cách đọc: với ít ảnh, chênh lệch dưới khoảng 2 điểm % chưa đáng tin. Nếu cấu hình 16 làm xấu đi rõ rệt một nhóm nào đó (ví dụ `grid` hay `tilt`), hãy tắt bằng `OCR_MAX_LINE_ASPECT=0` và ghi lại. Cấu hình 12 chỉ thử khi có thời gian: trên bộ tổng hợp, 12 cho CER long_line thấp hơn 16 chỉ 0.57 điểm trên 8 ảnh, và trong cùng thử nghiệm 12 làm hỏng `tilt_2` khi không có guard (đã sửa).

## (c) Đo CER trên ảnh chữ viết tay thật (OCR-03)

1. **Viết tay phiếu.** Viết theo `phieu-viet-tay.md`, mục 1 (37 dòng). Viết đúng từng chữ, giữ dấu thanh, đúng thứ tự như trong phiếu.
2. **Chụp và lưu ảnh** vào `datasets/ocr_eval/images/`. Ảnh chữ viết tay có thể chứa thông tin cá nhân. Thư mục này **chưa có trong `.gitignore`**, nên đừng `git add` nó. Thêm vào `.gitignore` trước khi chụp, hoặc chỉ commit `manifest.json` mà không commit ảnh.
3. **Tạo `datasets/ocr_eval/manifest.json`** theo `datasets/ocr_eval/manifest.example.json`. Mỗi mục có `id`, `image` (đường dẫn tương đối với file manifest), `ground_truth` (đúng từng ký tự như đã viết), `condition` và `writer`. Dùng các nhãn `clear`, `tilt`, `dim`, `grid`, `long_line` và `accented_caps` (cho các câu chữ hoa có dấu ở mục 25-29 của phiếu). Benchmark nhóm theo chuỗi nguyên văn của nhãn, nên viết đúng chính tả nhãn. File mẫu dùng `dim_angled` là ví dụ, không bắt buộc.
4. **Chạy benchmark** từ thư mục gốc repo, hai lần để có cả hai cấu hình:
   ```bash
   python tools/benchmark_ocr.py --manifest datasets/ocr_eval/manifest.json --out-dir out/real --tag real --warmup 1 --runs 1 --max-line-aspect 16 --save-overlays
   python tools/benchmark_ocr.py --manifest datasets/ocr_eval/manifest.json --out-dir out/real --tag real-a0 --warmup 1 --runs 1 --max-line-aspect 0 --save-overlays
   ```
   Kết quả: `out/real/results_real.json`, `out/real/report_real.md`, `out/real/results_real-a0.json`, `out/real/report_real-a0.md`. Thư mục `out/` đã bị git bỏ qua.

   Lưu ý: benchmark chạy trên máy tính bằng cùng model ONNX. Nó cho CER trên đúng các ảnh đã chụp, nhưng không thay thế việc đo trên điện thoại. Bước tiền xử lý Python và Dart vẫn khác nhau một chút (khoảng cắt lệch khoảng 3 px trên một ảnh đã kiểm tra). Số trên điện thoại mới là số của ứng dụng.

5. **Đưa kết quả vào hồ sơ.** Điền các bảng ở mục (b) và (f). Nếu bảng dài, tạo file chi tiết theo [mẫu bàn giao](../../coordination/handoffs/mau.md) và dẫn đường dẫn trong dòng HANDOVER.

## (d) Kiểm tra tay các ca

Với mỗi ca dưới đây, chụp, đọc kết quả app trên màn hình, ghi lại và đánh giá chủ quan:

- **Chụp nghiêng:** giữ điện thoại nghiêng tự nhiên 3 đến 8 độ. Xem cả hai cấu hình.
- **Dòng dài:** hai câu nối liền thành một dòng, tổng từ 90 ký tự trở lên. Đây là ca cắt dòng có tác dụng. Dòng `lines=` không cho biết số mảnh sau khi tách, vì nó đếm hộp trước khi tách (`lineCount = boxes.length`). Muốn biết có tách không, so sánh chính văn bản đọc được giữa cấu hình 16 và 0. `steps=` tăng khi một dòng được tách, vì tổng bước giải mã cộng theo từng mảnh.
- **Khoảng trắng chen giữa từ:** tìm khoảng trắng chen giữa một từ (ví dụ `M ặt`, `Ti ong`, `l ành`) và dấu câu có khoảng trắng thừa trước nó (ví dụ `khách . Giữa`). Đây là dấu hiệu của cắt dòng tại khoảng trống, và nó làm lỗi CER tăng. Ghi số lần gặp ở mỗi cấu hình trong cột Ghi chú của bảng A/B.
- **Thiếu sáng:** tắt bớt đèn, không dùng flash. Ghi có đọc được không.
- **Vở ô ly:** chụp cả đường kẻ ô. Ghi có đường kẻ nào bị đọc thành chữ không.
- **Chữ hoa có dấu:** ví dụ "ĐỊA CHỈ: SỐ 12 ĐƯỜNG LÊ LỢI, PHƯỜNG ĐỒNG XUÂN, QUẬN HOÀN KIẾM." Ghi các chữ có dấu bị sai.

Đối với ca dòng dài, nếu app đọc dừng giữa câu (ví dụ thiếu một câu cuối), hãy ghi đúng chỗ dừng. Đó là điểm yếu đã biết, không phải lỗi cài đặt.

## (e) Đo khởi động nguội và ML Kit dự phòng

Mỗi phiên ONNX (det, enc, dec) được tạo lần đầu khi cần, với thời gian chờ 20 giây. Mỗi lần suy luận (encoder, từng bước decoder) có thời gian chờ 15 giây (`inferenceTimeout` trong `vietocr_onnx_engine.dart`). Lần chụp đầu tiên sau khi mở app bao gồm thời gian nạp phiên.

1. **Đo khởi động nguội:**
   - Đóng hẳn app. Trên điện thoại, vuốt app ra khỏi danh sách gần đây, hoặc chạy `adb shell am force-stop com.ntruong1205.nhandienchuviettay`.
   - Mở app, chụp ảnh lần 1 (cùng một ảnh), ghi `total` của dòng `[VietOcrMetrics]` lần đầu.
   - Chụp lại cùng ảnh lần 2 (không đóng app), ghi `total`.
   - Chênh lệch `total` lần 1 và lần 2 là ước lượng thời gian nạp phiên. Ghi thêm `det`, `enc`, `dec` của cả hai lần.
2. **Theo dõi fallback:** mở log khi đo. Trên Windows:
   ```bash
   adb logcat | findstr "VietOcr"
   ```
   Nếu thấy `[VietOcr] Falling back due to error`, kết quả lần đó là của ML Kit, không phải của VietOCR. Ghi thời điểm, ảnh và nội dung lỗi. Không tin số CER của lần đó để so sánh.
3. **Phân biệt nguyên nhân chuyển ML Kit:** đọc dòng ngay sau `[VietOcr] Falling back due to error:`.
   - `TimeoutException after 0:00:20.000000` nghĩa là quá giờ khi tạo phiên (khởi tạo nguội).
   - `TimeoutException after 0:00:15.000000` nghĩa là quá giờ khi suy luận (encoder hoặc một bước decoder). Lỗi này xảy ra giữa chừng, không phải lúc khởi động.
   - Lỗi khác (ví dụ thiếu file model, lỗi đọc ảnh) ghi thông báo lỗi tương ứng.
   Dòng `[VietOcrMetrics]` cùng lần đó có `fallback=true` và `err=<thông báo lỗi>`, nên có thể đối chiếu bằng chính dòng đó.
4. **Ngưỡng cần báo lại ngay:** bất kỳ lần `fallback=true` nào, kèm `TimeoutException` (15 s hoặc 20 s), hoặc lần khởi động nguội vượt 20 giây.

## (f) Mẫu ghi kết quả và thiết bị

**Thiết bị:**

| Ngày đo | Người đo | Model Android | Phiên bản Android | ABI | RAM | Bản APK | Cờ `OCR_MAX_LINE_ASPECT` | Ghi chú |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| | | | | | | | | |

**Dòng `[VietOcrMetrics]`:** `total` là tổng thời gian từ đọc ảnh đến kết quả. `pre` là tiền xử lý ảnh. `det` là DBNet (gồm nạp phiên det lần đầu). `box` là tách hộp dòng. `enc` và `dec` là tổng thời gian encoder và decoder trên tất cả dòng. `rec` là tổng nhận dạng. `lines` là số hộp dòng trước khi tách (không phải số mảnh). `steps` là tổng số bước giải mã trên tất cả mảnh, nên tăng khi một dòng bị tách. `fallback=true` nghĩa là đã chuyển ML Kit, kèm `err=` nếu có lỗi. `steps` gần 128 cho một dòng có thể là chuỗi lặp, nên ghi lại ảnh và kết quả đó.

**Các cải tiến không đạt cổng, không cần thử trên điện thoại:**

| Cải tiến | Cờ | Trạng thái | Lý do |
| --- | --- | --- | --- |
| Chống nghiêng (deskew) | `OCR_DESKEW` | Tắt, chưa port Dart, không có tác dụng trong ứng dụng | Tilt_2 hỏng (CER 0.18% → 1.28%, ngưỡng 0.5 điểm) |
| Beam search | `OCR_BEAM_WIDTH` | Tắt, chưa nối vào runtime, không có tác dụng trong ứng dụng | Beam 3 chỉ giảm CER 0.12 điểm và chậm gấp 3.46 lần |

## Việc cần người nhận xử lý

- Người đo điền các bảng trên và tạo dòng HANDOVER mới khi có kết quả. Số liệu của phần này chưa có trong repo.
- Nếu cấu hình 16 làm xấu đi ít nhất một nhóm ca rõ rệt, đặt mặc định về 0 trong một thay đổi riêng và ghi lý do.
- Thêm `datasets/ocr_eval/images/` vào `.gitignore` trước khi chụp ảnh thật.
- Nhóm quyết định cách xử lý lỗi build AGP (xem mục (a)) trước khi phát hành.

---

# OCR-08: camera quét trực tiếp và dịch trên điện thoại thật

**Trạng thái: Chờ review. Chưa kiểm chứng trên điện thoại thật.**

Nhánh `feat/ocr-08-camera-truc-tiep`, phạm vi commit `git log 9bfad22..HEAD`. Kế hoạch: [docs/superpowers/plans/2026-12-09-camera-truc-tiep-va-tich-hop.md](../superpowers/plans/2026-12-09-camera-truc-tiep-va-tich-hop.md). Dòng bàn giao: [nhật ký bàn giao](../../coordination/handoffs/HANDOVER.md), mục Công việc chung.

Lần chạy trên máy ảo x86_64 (Android 16, API 36) đã làm một phần các bước dưới đây, xem [ket-qua.md](ket-qua.md#chạy-thử-trên-emulator-ocr-08). Máy ảo không đại diện cho điện thoại thật: camera ảo chỉ có cảnh tổng hợp không có chữ, CPU và GPU phần mềm, và Wi-Fi của máy ảo không phải của người dùng. Vì vậy mọi số đo trên điện thoại thật phải làm lại.

## Cần đo trên điện thoại thật

1. **Bảng chọn chế độ.** Bấm nút "Chụp ảnh chữ viết tay" thì hiện bảng "Chụp ảnh" và "Quét trực tiếp". Ghi: bảng hiện đúng, chọn "Chụp ảnh" đi đến luồng chụp cũ, quay lại không mất văn bản đang có.
2. **Quyền camera, luồng thật.** Lần đầu chọn "Quét trực tiếp", hộp thoại quyền của hệ điều hành hiện ra. Thử hai trường hợp:
   - Chọn "Chỉ lần này" hoặc "Trong khi dùng ứng dụng": màn hiện xem trước.
   - Chọn "Không cho phép": phải thấy "Chưa cấp quyền camera. Hãy cấp quyền trong Cài đặt rồi thử lại." và màn không tự hỏi quyền lại. Bấm "Thử lại" mới hỏi lại.
   - Hộp thoại làm app ở trạng thái inactive. App chỉ giải phóng camera khi chuyển xuống nền (paused hoặc hidden), nên hộp thoại không làm camera tắt. Ghi nếu thấy khác.
3. **Độ trễ quét trực tiếp (từ khung đứng yên đến chữ).** Giữ máy yên, ghi giờ lúc trạng thái "Giữ yên máy để quét" và giờ lúc chữ đầu tiên hiện trên màn. Song song, đọc `[VietOcrMetrics] total=...` từ logcat để có thời gian xử lý phía app. Ghi riêng lần đầu (nạp phiên det, enc, dec) và các lần sau. Số đo trên máy ảo (lần đầu khoảng 18,7 s) chỉ là để biết cấu trúc log, không dùng làm mốc.
4. **Nóng máy và pin sau 5 phút.** Cắm sạc tắt, máy đầy đủ pin, quét liên tục 5 phút ở màn quét trực tiếp. Ghi pin trước và sau (`adb shell dumpsys battery`), cảm giác nóng ở mặt sau và khung máy, và có hiện cảnh báo nhiệt hay không.
5. **Chữ viết tay thật, live so với chụp.** Viết một trang theo `phieu-viet-tay.md`. Chụp cùng trang bằng "Chụp ảnh" và bằng "Quét trực tiếp" (cùng ánh sáng, cùng khoảng cách). So hai văn bản với nhãn đúng bằng `tools/ocr_metrics.py` như mục (b). Ghi cả hai, và ghi chữ nào khác nhau.
6. **Cảnh nhiều dòng.** Viết 3 đến 4 dòng liên tiếp. Ghi số dòng đọc được, dòng nào bị gộp, bị tách, hoặc mất.
7. **Dịch sang tiếng Anh.**
   - Lần đầu, khi có Wi-Fi: bật công tắc "Dịch sang tiếng Anh". Ghi thời gian từ lúc bật đến khi có "Bản dịch", và có thấy "Đang dịch…" hay không.
   - Lần đầu, khi không có Wi-Fi (dữ liệu di động đang bật): phải thấy "Cần Wi-Fi lần đầu để tải mô hình dịch (tiếng Việt và tiếng Anh)." Ghi đúng dòng đó.
   - Chất lượng: ghi ba câu viết tay, văn bản OCR và bản dịch. Giả định A1 (tiếng Việt sang tiếng Anh) chưa được chủ sản phẩm xác nhận, nên mọi nhận xét về chất lượng chỉ là ý kiến người đo.
8. **Ảnh thu nhỏ.** Sau khi chụp, thẻ "Văn bản OCR gốc" hiện ảnh thu nhỏ. Ghi thu nhỏ có hiện đúng ảnh vừa chụp không, và chạm vào thì điều gì xảy ra.
9. **Vòng đời camera.** Vào màn quét, thoát, rồi mở lại ngay (trong vài giây). Ghi có lỗi camera, có màn đen, hay có thông báo lỗi không. Đưa app xuống nền rồi mở lại: camera phải tắt khi xuống nền và mở lại khi quay về.

## Bảng kết quả

| Mục | Ngày | Thiết bị, Android, ABI | Kết quả (đạt, không đạt, chưa đo) | Số liệu | Ghi chú |
| --- | --- | --- | --- | --- | --- |
| 1. Bảng chọn chế độ | | | | | |
| 2a. Quyền, chấp nhận | | | | | |
| 2b. Quyền, từ chối | | | | | |
| 3. Độ trễ, lần đầu | | | | | |
| 3. Độ trễ, các lần sau | | | | | |
| 4. Nóng máy và pin (5 phút) | | | | | |
| 5. Chữ viết tay: live so với chụp | | | | | |
| 6. Cảnh nhiều dòng | | | | | |
| 7a. Dịch, có Wi-Fi lần đầu | | | | | |
| 7b. Dịch, không Wi-Fi lần đầu | | | | | |
| 7c. Chất lượng bản dịch | | | | | |
| 8. Ảnh thu nhỏ | | | | | |
| 9. Mở lại nhanh, nền rồi quay về | | | | | |

## Lệnh đo

```bash
# Log phía app (chỉ dòng liên quan)
adb logcat -v time | grep -E "VietOcr|Falling back|CameraException|CameraX"

# Pin trước và sau 5 phút
adb shell dumpsys battery

# Gói cài trên máy
adb shell dumpsys package com.ntruong1205.nhandienchuviettay | grep CAMERA
```

Thời gian trễ: ghi giờ lúc trạng thái "Giữ yên máy để quét" và giờ lúc chữ hiện bằng đồng hồ điện thoại, rồi so với dòng `[VietOcrMetrics]` có cùng giờ trong `-v time`.

## Các vấn đề đã biết (ghi từ quá trình làm; mục đã sửa được ghi rõ)

- **Rời màn không hủy OCR đang chạy.** Rời màn quét trực tiếp, hoặc đưa app xuống nền, không hủy lần nhận dạng đang chạy. Lần đó chạy nốt ở nền và kết quả bị bỏ. Điều này trái với mục tiêu "không còn OCR chạy ngầm" của kế hoạch (`docs/superpowers/plans/2026-12-09-camera-truc-tiep-va-tich-hop.md`). Từ commit `270afc8`, mọi lần nhận dạng của màn đi qua `SerializedPhotoTextRecognizer` (xếp hàng FIFO), nên lần chụp hoặc quét sau phải chờ lần cũ xong; trên màn chính, nút camera tắt và có thanh tiến trình trong lúc chờ. Hủy thật, tức kiểm tra giữa các dòng bên trong `VietOcrPhotoTextRecognizer.recognize`, là việc để làm sau. Chưa kiểm chứng trên điện thoại thật: thời gian chờ thực tế.
- **Trạng thái sau khi quét xong (hành vi, không phải lỗi).** Khi đã có chữ, trạng thái là `showing` và nhãn trên màn quét trống; nhãn "Giữ yên máy để quét" không còn hiện. Khi cảnh đứng yên, màn không quét lại. Sau 30 giây không đổi cảnh, trạng thái thành tạm dừng với nhãn "Đã tạm dừng, chạm để quét tiếp"; chạm khung camera lúc đó mới quét lại. Nếu cảnh đổi và đứng yên, màn tự quét lại. Dùng mốc này khi đo mục 3 và mục 9.
- **Thiếu thời gian chờ.** `capture()` (lệnh chụp của plugin camera) và đường dự phòng ML Kit không có thời gian chờ. Nếu một lần bị treo, màn quét trực tiếp kẹt ở "Đang đọc…" tới khi người dùng rời màn. Trên màn chính, nút camera và thanh tiến trình giữ nguyên tới khi việc đó kết thúc, và không có nút huỷ nên chỉ thoát bằng cách đóng app. Chưa kiểm chứng trên điện thoại thật.
- **Quyền ghi âm và ghi ngoài bị gộp vào manifest.** Plugin camera khai báo `RECORD_AUDIO` và `WRITE_EXTERNAL_STORAGE` (tối đa SDK 28); manifest gộp của app có cả hai, dù app không ghi âm. Trước khi phát hành lên Play, cân nhắc `tools:node="remove"` cho hai quyền này. Chưa thử.
- **`// ignore: deprecated_member_use` ở ba file sản xuất.** `capture_mode_sheet.dart`, `live_scan_page.dart` và `translation_views.dart` đều có dòng này, che cảnh báo deprecation của `package:flutter/material.dart` vốn được tính trong cơ sở 16 cảnh báo của analyze. Gỡ là việc để làm sau, cùng lúc với việc xử lý deprecation.
- **Ảnh chụp từ quét tài liệu hoặc image_picker không bị xoá.** Code của app không xoá ảnh tạm do `DocumentScannerPhotoSource` và `ImagePickerPhotoSource` trả về (đã kiểm tra bằng đọc mã). Lỗi có sẵn trước nhánh này.
- **Đua khi mở lại.** Rời màn rồi mở lại ngay có thể gây lỗi camera. Chưa tái hiện được ổn định (xem ket-qua.md).
- **Ảnh JPEG bị rò (đã sửa).** Trước đây, nếu lần chụp hoàn tất sau khi nguồn camera đã giải phóng thì ảnh tạm không bị xoá. Từ commit `14ea29d`, `CameraLiveSource.recordCapture` xoá ảnh đó và ném `StateError`. Test đơn vị chỉ gọi nhánh này sau `dispose`; không tái hiện được thời điểm đua thật trên camera.
- **Xoá ảnh chụp cuối.** Khi màn đóng, ảnh chụp cuối có thể bị xoá trong lúc nhận dạng vẫn đang đọc nó (kết quả bị bỏ, không hiện).
- **Lỗi camera sau khi đóng.** Một `CameraException` không phải lỗi quyền, xảy ra sau khi đóng, có thể hiện thông báo lỗi khi quay lại màn.
- **Khoá mở lại có thể kẹt.** Nếu việc giải phóng camera không hoàn tất, cờ đang mở lại không được xoá, và lần mở sau bị bỏ qua.
- **Dịch trực tiếp không có debounce.** Mỗi lần văn bản đổi là một lần dịch.
- **Không huỷ lệnh dịch gốc.** Lệnh dịch đang chạy không bị huỷ khi màn đóng.
- **Bộ dịch không được đóng trong production.** `dispose()` của bộ dịch không được gọi ở app thật, nên bộ dịch sống suốt vòng đời app.
- **Công tắc dịch trên thẻ.** Công tắc hiện khi thẻ thu gọn, nhưng văn bản OCR gốc chỉ hiện khi mở thẻ.
- **Dòng `[VietOcr] Falling back due to error`** vẫn là dấu hiệu chuyển sang ML Kit, như OCR-07 (mục (e)).

## Việc cần người nhận xử lý

- Người có điện thoại Android thật điền bảng trên và tạo dòng bàn giao mới nếu có kết quả.
- Chủ sản phẩm xác nhận giả định A1 (dịch tiếng Việt sang tiếng Anh, model tải qua Wi-Fi) và A3 (chỉ hiện khung chữ dưới camera, chưa vẽ chữ lên từng dòng).
- Nếu độ trễ quét trực tiếp quá chậm trên máy thật, quyết định hạ `minInterval` (mặc định 1500 ms) hoặc chỉ quét theo yêu cầu.
