# Cải thiện nhận diện chữ viết tay tiếng Việt (OCR-07) — Kế hoạch triển khai

> **Cho agent thực thi:** BẮT BUỘC dùng superpowers:subagent-driven-development (khuyến nghị) hoặc superpowers:executing-plans để làm từng task. Các bước dùng checkbox (`- [ ]`).

**Mục tiêu:** Nâng độ chính xác của pipeline OCR chữ viết tay (DBNet + VietOCR ONNX) trên mọi ký tự tiếng Việt, đo được hoàn toàn trên máy này (không camera), rồi bàn giao cho thành viên có điện thoại thật kiểm chứng.

**Kiến trúc:** Đo trước, sửa sau. Xây bộ đo theo ký tự tiếng Việt và bộ ảnh tổng hợp bao phủ toàn bộ chữ cái có dấu (Python, chạy trên desktop). Mỗi cải tiến (chống nghiêng, cắt dòng quá dài, beam search) được viết ở Python trước, chỉ đưa sang Dart khi số đo cho thấy có lợi, và đi kèm cờ bật/tắt để người thử trên máy thật so sánh trước/sau.

**Công nghệ:** Flutter 3.50 / Dart ^3.13.7, `flutter_onnxruntime`, `package:image`; Python 3.13 + `onnxruntime` + `Pillow` + `numpy` (đã có sẵn trên máy); Android emulator (`adb` có tại `C:\Android\Sdk`).

**Tài liệu gốc (spec):** mục "Mục tiêu và giả định" ngay bên dưới (chưa có file thiết kế riêng). Bối cảnh: `docs/kien-truc.md`, `coordination/handoffs/HANDOVER.md`.

## Mục tiêu và giả định

- Trần của model không phải là tập ký tự: kiểm tra `assets/models/ocr/vietocr_vocab.txt` cho thấy 233 token đã chứa đủ nguyên âm có dấu, `đ` và chữ hoa tiếng Việt. Task 1 ghim điều này bằng test.
- Điểm yếu đã biết từ `HANDOVER.md` (OCR-05): ảnh nghiêng 3° có CER 33,96% trong khi ảnh rõ, mờ, ô ly là 0%. Dòng có tỷ lệ rộng/cao > 32 bị ép hẹp ngang vì `targetW` bị chặn ở 1024 trong `prepareLineTensor`. Bộ giải mã VietOCR đang tham lam (greedy), không dùng token confidence.
- Ảnh tổng hợp từ font chữ viết tay KHÔNG thay được chữ người thật. Nó dùng để phát hiện lỗi cơ học (nghiêng, dài, thiếu dấu) và so trước/sau. Con số CER thật chỉ có sau khi thành viên kia chụp trên máy thật (OCR-03, Task 8).
- **Không làm (non-goals):** huấn luyện/fine-tune lại VietOCR (cần GPU và dữ liệu thật; là việc sau), dùng độ tin cậy OCR để điều khiển bộ chính tả, sửa giao diện, sửa luồng camera.
- Trọng số fine-tune `vietocr_htr_v2` chỉ có ở máy tác giả. Trên máy này dùng `setup_ocr_models.py --source baseline` (tải ~80 MB từ HuggingFace, cần xin phép người dùng trước khi tải). Mọi so sánh trước/sau phải dùng CÙNG một bộ trọng số.

## Ràng buộc chung

- Nhánh làm việc `feat/ocr-07-cai-thien-nhan-dien` cắt từ `develop`, merge lại vào `develop` ở Task 8 (đúng quy ước `feat/<mã>-<mô tả>` của `AGENTS.md`).
- Trước mỗi commit Dart: `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze --no-pub`, `flutter test --no-pub` phải đạt. Python: `$env:PYTHONPATH='tools'; python -m unittest discover -s tools -p "test_*.py"`.
- Không commit file `.onnx`, ảnh dữ liệu riêng tư hay APK. Chỉ commit ảnh fixture nhỏ (mỗi ảnh ≤ 100 KB, tổng ≤ 500 KB) trong `test/fixtures/ocr/`.
- Tiền xử lý Dart và Python phải khớp nhau (làm tròn kiểu Dart `_dart_round`, tiền lệ sai lệch tensor ≤ 0.0078). Mọi thay đổi ở một bên phải có test đối chiếu bên kia.
- Không bịa số liệu: mọi con số CER/thời gian ghi vào docs phải do lệnh thật in ra; không chạy được thì ghi `Chưa chạy` kèm lý do.
- Chỉ bật mặc định một cải tiến khi qua "cổng quyết định" của task đó. Qua hay không đều ghi kết quả vào `docs/ocr-improvement/ket-qua.md`.
- Văn bản, ghi chú, docs bằng tiếng Việt; định danh trong code bằng tiếng Anh như hiện tại.
- Cuối mỗi task kết thúc nhiệm vụ phải thêm dòng vào `HANDOVER.md` (mục **Công việc chung**) theo `AGENTS.md`.

## Trọng tâm review

Các đầu vào mà spec ngầm yêu cầu nhưng khó bị phát hiện; mỗi dòng có test ở task sở hữu:

1. Ảnh trống hoặc không có chữ: chống nghiêng trả 0°, không crash, kết quả OCR vẫn là chuỗi rỗng (Task 4).
2. Ảnh đã thẳng không bị xoay nhầm vì nhiễu hoặc ô ly; xoay xong phần góc lộ ra phải tô TRẮNG, không phải đen (Task 4).
3. Dòng một từ hoặc rất ngắn không bị cắt đôi; dòng dài không có khoảng trống nào đủ rộng thì giữ nguyên một dòng thay vì cắt giữa chữ (Task 5).
4. Chữ hoa có dấu chồng cao (`Ổ`, `Ễ`, `Ặ`) ở dòng sát nhau không bị cắt mất dấu sau khi xoay hoặc cắt dòng (Task 2, 4, 5).
5. Beam search với đầu ra rỗng ngay (`<eos>` đầu tiên) hoặc hai nhánh bằng điểm: kết quả xác định, không chọn token `<pad>`/`<sos>`/`<mask>` (Task 6).

---

## Task 0: Nhánh làm việc và môi trường đo gốc

**Files:**
- Modify: `coordination/tasks.md` (thêm dòng OCR-07, trạng thái `Đang làm`)

**Interfaces:**
- Produces: nhánh `feat/ocr-07-cai-thien-nhan-dien`; model OCR trong `assets/models/ocr/` (không commit); file giữ chỗ `assets/models/spelling_best_int8.onnx` cục bộ (không commit) để `flutter test` build được asset bundle.

- [ ] **Bước 1: Đồng bộ `develop`.** `git fetch origin`; `git switch -c develop --track origin/develop`; `git merge --ff-only origin/main` (nếu không fast-forward được thì dừng và hỏi người dùng). Tạo nhánh `feat/ocr-07-cai-thien-nhan-dien` từ `develop`.
- [ ] **Bước 2: Xin phép người dùng rồi tải model baseline:** `python tools/setup_ocr_models.py --source baseline`. Sau đó `git status` phải sạch với `assets/models/ocr/vietocr_vocab.txt` (script từng ghi đè file này, báo cáo OCR-02 đã ghi nhận; nếu bị đổi, `git checkout -- assets/models/ocr/vietocr_vocab.txt`).
- [ ] **Bước 3: Tạo file giữ chỗ 0 byte `assets/models/spelling_best_int8.onnx`** (thiếu nó `flutter test` lỗi "Failed to build asset bundle"). Xác nhận `git status` không liệt kê file này.
- [ ] **Bước 4: Chạy bộ test hiện có làm mốc.** `flutter test --no-pub` mong đợi 63/63 đạt; Python OCR tests (5 file `test_ocr_*`, `test_benchmark_ocr`, `test_setup_ocr_models`) mong đợi đạt; `test_export_spelling_onnx.py` được phép lỗi do thiếu `torch`.
- [ ] **Bước 5: Chạy `python tools/benchmark_ocr.py --synthetic-smoke --out-dir out/baseline-smoke`** để chắc model baseline chạy được; ghi số in ra vào ghi chú tạm (chưa commit).
- [ ] **Bước 6: Commit** dòng OCR-07 trong `tasks.md`: `docs(coordination): open OCR-07 [OCR-07]`.

## Task 1: Số đo theo ký tự tiếng Việt và test độ phủ vocab

**Files:**
- Modify: `tools/ocr_metrics.py` (thêm hàm, không đổi hàm cũ)
- Test: `tools/test_ocr_metrics.py`
- Create: `tools/test_vocab_coverage.py`

**Interfaces:**
- Produces trong `tools/ocr_metrics.py`:
  - `VIETNAMESE_LETTERS: str` — đủ 89 chữ thường và 89 chữ hoa (12 nguyên âm × 6 dạng thanh + 17 phụ âm, gồm `đ`/`Đ`), dạng NFC.
  - `strip_tone(ch: str) -> str` — bỏ 5 dấu thanh, giữ dấu mũ/móc/trăng (`ấ` → `â`).
  - `vietnamese_char_report(pairs: Sequence[tuple[str, str]], top_confusions: int = 20) -> dict` với `pairs` là (đáp án, dự đoán). Khóa trả về: `per_char: dict[str, {"total": int, "correct": int, "recall": float}]` (chỉ ký tự có mặt trong đáp án), `tone_only_error_rate: float`, `diacritic_error_rate: float`, `confusions: list[{"ref": str, "hyp": str, "count": int}]` sắp giảm dần theo `count`. Căn hàng bằng Levenshtein trên ký tự NFC có truy vết. `diacritic_error_rate` = tỷ lệ ký tự đáp án có dấu bị nhận thành ký tự khác cùng chữ cái gốc ASCII; `tone_only_error_rate` là phần của nó mà `strip_tone` hai bên bằng nhau.

- [ ] **Bước 1: Viết test lỗi** trong `tools/test_ocr_metrics.py`:
  - `test_report_counts_tone_only_error`: `pairs=[("học sinh", "hoc sinh")]` → `per_char["ọ"]` có `total == 1`, `correct == 0`; `tone_only_error_rate == 1/1`; `confusions[0] == {"ref": "ọ", "hyp": "o", "count": 1}`.
  - `test_report_distinguishes_hat_from_tone`: `("câu", "cầu")` đếm là tone-only; `("câu", "cau")` KHÔNG là tone-only nhưng đếm vào `diacritic_error_rate`.
  - `test_report_ignores_ascii_in_per_char_denominator_of_diacritic_rate`: `("abc", "abc")` → `diacritic_error_rate == 0.0` (mẫu số 0 trả 0.0, không chia cho 0).
  - `test_report_normalizes_nfd_input`: đáp án NFC, dự đoán NFD cùng chữ → mọi `recall == 1.0`.
- [ ] **Bước 2: Chạy `python -m unittest tools.test_ocr_metrics`** (với `PYTHONPATH=tools`): mong đợi FAIL vì hàm chưa tồn tại.
- [ ] **Bước 3: Cài đặt** các hàm trên trong `tools/ocr_metrics.py`. Chuẩn hóa NFC trước khi căn hàng.
- [ ] **Bước 4: Viết `tools/test_vocab_coverage.py`:** đọc `assets/models/ocr/vietocr_vocab.txt` (thay `\r\n`), khẳng định mọi ký tự trong `VIETNAMESE_LETTERS` có trong vocab; thông báo lỗi liệt kê ký tự thiếu.
- [ ] **Bước 5: Chạy cả hai file test:** mong đợi PASS.
- [ ] **Bước 6: Commit:** `feat(ocr): add Vietnamese per-character metrics and vocab coverage test [OCR-07]`.

## Task 2: Bộ ảnh tổng hợp phủ mọi chữ cái và phiếu viết tay cho máy thật

**Files:**
- Create: `tools/make_vi_coverage_set.py`, `tools/test_make_vi_coverage_set.py`
- Modify: `.gitignore` (thêm `datasets/ocr_eval/synthetic_vi/`)

**Interfaces:**
- Consumes: `VIETNAMESE_LETTERS` từ Task 1; schema manifest của `datasets/ocr_eval/manifest.example.json` (`id`, `image`, `ground_truth`, `condition`, `writer`).
- Produces trong `tools/make_vi_coverage_set.py`:
  - `build_coverage_sentences(min_per_letter: int = 3) -> list[str]` — câu tiếng Việt tự nhiên, xác định (không ngẫu nhiên), mỗi chữ trong `VIETNAMESE_LETTERS` xuất hiện ≥ `min_per_letter` lần; có ít nhất 10 câu dài ≥ 60 ký tự.
  - `font_supported_chars(font_path: str) -> set[str]` — ký tự mà font vẽ ra glyph khác glyph `.notdef`.
  - `render_sample(text: str, font_path: str, condition: str, rng: random.Random) -> PIL.Image.Image`, `condition` ∈ `clear`, `tilt_2`, `tilt_5`, `dim`, `grid`, `blur`, `long_line`. Ảnh nghiêng xoay đúng ±2°/±5° với nền trắng; `long_line` ghép nhiều câu thành một dòng ≥ 90 ký tự.
  - CLI: `--font-dir <dir>` (bắt buộc), `--out-dir`, `--seed` (mặc định 7), `--emit-fixtures <dir>`, `--write-sheet <md path>`. Ghi `manifest.json` cùng schema. Font nào không phủ đủ `VIETNAMESE_LETTERS` thì bị bỏ qua và in tên font; không có font nào đủ thì thoát mã ≠ 0 với thông báo rõ.

- [ ] **Bước 1: Viết test lỗi** trong `tools/test_make_vi_coverage_set.py`:
  - `test_every_letter_appears_at_least_three_times`: đếm từng chữ trong `build_coverage_sentences()` ≥ 3.
  - `test_sentences_are_deterministic`: hai lần gọi trả cùng danh sách.
  - `test_render_tilt_rotates_by_requested_angle`: với font bất kỳ tìm được trong `C:\Windows\Fonts`, ước lượng góc của ảnh `tilt_5` bằng hình chiếu (hoặc so với `clear`) lệch ≤ 1° so với 5°; bỏ qua test (`skipTest`) nếu máy không có font nào.
  - `test_render_is_seeded`: cùng `rng` seed cho ảnh giống hệt (so byte).
  - `test_font_without_vietnamese_glyphs_is_rejected` dùng font không phủ Vietnamese nếu có, nếu không thì `skipTest`.
- [ ] **Bước 2: Chạy test, mong đợi FAIL.**
- [ ] **Bước 3: Cài đặt** theo chữ ký trên. Thêm điều kiện `grid` vẽ ô ly xanh nhạt, `dim` giảm sáng cộng gradient bóng, `blur` làm mờ nhẹ. Chọn font: ưu tiên font chữ viết tay tìm thấy trong `--font-dir` (người dùng tự đặt font OFL hỗ trợ tiếng Việt; không tự tải font nếu chưa được phép), rồi font Windows như Segoe Print/Ink Free nếu phủ đủ.
- [ ] **Bước 4: Chạy test, mong đợi PASS.** Sau đó chạy CLI thật để sinh bộ tại `datasets/ocr_eval/synthetic_vi/` (≥ 7 điều kiện × ≥ 8 câu) và một lần `--emit-fixtures test/fixtures/ocr/` (đúng 3 ảnh nhỏ: `clear.png`, `tilt_3.png`, `long_line.png` kèm `expected.json` chứa đáp án).
- [ ] **Bước 5: Sinh `docs/ocr-improvement/phieu-viet-tay.md`** bằng `--write-sheet`: danh sách câu để thành viên kia tự viết tay lên giấy và chụp, kèm manifest mẫu điền sẵn `ground_truth`, cột điều kiện cần chụp (thẳng, nghiêng, thiếu sáng, vở ô ly, dòng dài). Mỗi chữ cái có dấu phải xuất hiện ≥ 3 lần trong phiếu.
- [ ] **Bước 6: Commit:** `feat(ocr): add synthetic Vietnamese coverage set and handwriting sheet [OCR-07]`.

## Task 3: Đo gốc và xếp hạng điểm yếu

**Files:**
- Modify: `tools/benchmark_ocr.py` (thêm báo cáo ký tự vào JSON và Markdown), `tools/test_benchmark_ocr.py`
- Create: `docs/ocr-improvement/ket-qua.md`

**Interfaces:**
- Consumes: `vietnamese_char_report` (Task 1), bộ `datasets/ocr_eval/synthetic_vi/manifest.json` (Task 2); các bản ghi của `evaluate_manifest` (xác nhận tên khóa chứa đáp án và dự đoán trước khi dùng).
- Produces: JSON báo cáo có thêm khóa `char_report` (đầu ra Task 1, cả toàn bộ lẫn theo `condition`); cờ CLI `--tag <chuỗi>` ghi vào tên file báo cáo; bảng "Nhận diện theo ký tự" trong Markdown (20 ký tự recall thấp nhất, top nhầm lẫn).

- [ ] **Bước 1: Viết test lỗi:** `test_report_includes_char_report` chạy `--synthetic-smoke` giả (có thể bơm bản ghi giả vào hàm render) và khẳng định JSON có `char_report.per_char` và Markdown có mục "Nhận diện theo ký tự". Chạy, mong đợi FAIL.
- [ ] **Bước 2: Cài đặt** mở rộng báo cáo; chạy lại test, mong đợi PASS.
- [ ] **Bước 3: Chạy đo gốc:** `python tools/benchmark_ocr.py --manifest datasets/ocr_eval/synthetic_vi/manifest.json --out-dir out/baseline --tag baseline --with-spelling --warmup 1 --runs 1`. Chạy lần nữa với chính tả tắt để tách đóng góp của OCR thuần.
- [ ] **Bước 4: Ghi `docs/ocr-improvement/ket-qua.md`:** bảng CER/WER theo điều kiện, 20 ký tự yếu nhất, `tone_only_error_rate`, thời gian trung bình mỗi ảnh, tên bộ trọng số đã dùng. Kết luận xếp hạng điểm yếu để quyết định thứ tự Task 4–6 (mặc định: nghiêng → dòng dài → beam).
- [ ] **Bước 5: Commit:** `feat(ocr): report per-character accuracy and record baseline [OCR-07]`.

## Task 4: Chống nghiêng trang (Python trước, Dart sau) và cờ cấu hình

**Files:**
- Modify: `tools/ocr_benchmark_runner.py` (`preprocess_page`), `lib/features/recognition/data/handwriting_image_preprocessor.dart` (`preprocess`, `PreprocessedPage`), `lib/features/recognition/data/vietocr_photo_text_recognizer.dart`
- Create: `lib/features/recognition/data/ocr_pipeline_options.dart`, `test/features/recognition/ocr_pipeline_options_test.dart`
- Test: `tools/test_ocr_benchmark_runner.py`, `test/features/recognition/handwriting_image_preprocessor_test.dart`

**Interfaces:**
- Produces (Python): `estimate_skew_degrees(dark: np.ndarray, max_deg: float = 8.0, step: float = 0.5) -> float`; `rotate_rgb(image: PIL.Image.Image, degrees: float) -> PIL.Image.Image` (bicubic, `expand=True`, nền trắng 255). Quy ước dấu: giá trị trả về là góc (độ) cần xoay NGƯỢC chiều kim đồng hồ, theo ảnh hiển thị, để dòng chữ nằm ngang. Chỉ xoay khi `abs(góc) >= 0.75`. Tham số mới `deskew: bool = False` của `OcrBenchmarkRunner`.
- Produces (Dart): `static double HandwritingImagePreprocessor.estimateSkewDegrees(Float32List dark, int width, int height, {double maxDegrees = 8.0, double stepDegrees = 0.5})` cùng quy ước dấu; `preprocess(Uint8List imageBytes, {bool deskew = false})`; `PreprocessedPage.skewDegrees: double`.
- Produces (Dart): `final class OcrPipelineOptions` với `const OcrPipelineOptions({bool deskew = false, int maxLineAspect = 0, int beamWidth = 1})` (`maxLineAspect == 0` là tắt) và `factory OcrPipelineOptions.fromEnvironment()` đọc `bool.fromEnvironment('OCR_DESKEW')`, `int.fromEnvironment('OCR_MAX_LINE_ASPECT')`, `int.fromEnvironment('OCR_BEAM_WIDTH', defaultValue: 1)`. `VietOcrPhotoTextRecognizer` nhận tham số `OcrPipelineOptions options = const OcrPipelineOptions()`.

- [ ] **Bước 1: Test Python lỗi:** `test_estimate_skew_recovers_synthetic_tilt` (ảnh `clear` xoay 3° bằng `rotate_rgb`, `estimate_skew_degrees` trả `3.0 ± 0.5` theo quy ước dấu); `test_blank_page_has_zero_skew` (mảng trắng và mảng nhiễu ngẫu nhiên cố định seed đều trả `0.0`); `test_rotate_fills_corners_white` (pixel góc ảnh sau xoay 5° bằng `(255,255,255)`); `test_straight_grid_page_is_not_rotated` (ảnh `grid` thẳng → góc tuyệt đối < 0.75).
- [ ] **Bước 2: Chạy, mong đợi FAIL. Cài đặt** thuật toán: thu nhỏ `dark` về cạnh dài ~400 px, với mỗi góc thử trong `[-max_deg, max_deg]` tính phương sai của hình chiếu theo hàng, chọn góc cực đại; trả 0.0 khi độ chênh phương sai tốt nhất so với góc 0 nhỏ hơn 5%. Chạy lại, mong đợi PASS.
- [ ] **Bước 3: Cổng quyết định.** Chạy benchmark với `--tag deskew` (thêm cờ `--deskew` cho CLI). CHẤP NHẬN khi CER của `tilt_2` và `tilt_5` giảm, và không điều kiện nào khác tăng quá 0.5 điểm phần trăm tuyệt đối. Ghi cả hai kết quả vào `ket-qua.md`. Không qua cổng thì dừng task tại đây, ghi lý do, không port sang Dart.
- [ ] **Bước 4 (chỉ khi qua cổng): Test Dart lỗi** trong `handwriting_image_preprocessor_test.dart`: `estimateSkewDegrees` trên `test/fixtures/ocr/tilt_3.png` trả `3.0 ± 0.5` và lệch ≤ 0.5° so với Python trên cùng ảnh (hằng số kỳ vọng lấy từ lần chạy Python, ghi chú nguồn); `preprocess(bytes, deskew: true)` trên ảnh trắng trả `skewDegrees == 0.0` và không ném lỗi; góc sau xoay là nền trắng. Thêm `ocr_pipeline_options_test.dart`: giá trị mặc định (`deskew false`, `maxLineAspect 0`, `beamWidth 1`).
- [ ] **Bước 5: Cài đặt Dart** theo chữ ký trên: xoay ảnh gốc ngay sau `bakeOrientation`, trước khi thu nhỏ; dùng nội suy bicubic và tô trắng phần lộ ra (`package:image` mặc định tô trong suốt/đen, phải tô trắng tường minh). Kết nối `OcrPipelineOptions.deskew` qua `Isolate.run` trong `VietOcrPhotoTextRecognizer`.
- [ ] **Bước 6: Chạy bộ kiểm tra Dart và Python đầy đủ, mong đợi PASS.** Nếu qua cổng, đặt mặc định `deskew = true` trong `OcrPipelineOptions` và cập nhật test mặc định tương ứng.
- [ ] **Bước 7: Commit:** `feat(ocr): add page deskew and OcrPipelineOptions switches [OCR-07]`.

## Task 5: Cắt dòng quá dài tại khoảng trống thay vì ép hẹp

**Files:**
- Modify: `tools/ocr_benchmark_runner.py`, `lib/features/recognition/data/handwriting_image_preprocessor.dart` (`prepareLineTensor` giữ nguyên chữ ký), `lib/features/recognition/data/vietocr_photo_text_recognizer.dart`
- Test: `tools/test_ocr_benchmark_runner.py`, `test/features/recognition/handwriting_image_preprocessor_test.dart`, `test/features/recognition/vietocr_photo_text_recognizer_test.dart`

**Interfaces:**
- Consumes: `OcrPipelineOptions.maxLineAspect` (Task 4).
- Produces (Dart): `static List<LineBox> HandwritingImagePreprocessor.splitWideBoxes({required List<LineBox> boxes, required Float32List cleanDark, required int detWidth, required int detHeight, required int workWidth, required int workHeight, required int maxAspect})` — hộp có `width / height > maxAspect` được cắt tại cột trống (không có mực, rộng ≥ 0.6 × chiều cao hộp) gần nhất điểm chia đều lý tưởng; mỗi mảnh có `width / height <= maxAspect` nếu tìm được khoảng trống, ngược lại giữ nguyên hộp. Thứ tự trả về là thứ tự đọc (trái sang phải, trên xuống dưới). Bản Python cùng tên `split_wide_boxes` với tham số tương ứng.
- Produces: `VietOcrPhotoTextRecognizer.recognize` ghép các mảnh cùng một dòng bằng một dấu cách và các dòng bằng `\n`.

- [ ] **Bước 1: Test Python lỗi:** hộp 1200×40 với khoảng trống tại cột 600 và `maxAspect = 16` → hai hộp có cạnh chung tại khoảng trống; hộp một từ (80×40) → không đổi; hộp dài không có khoảng trống → không đổi; hộp cắt không làm mất vùng dấu (đỉnh/đáy mỗi mảnh bằng hộp gốc).
- [ ] **Bước 2: Chạy, mong đợi FAIL. Cài đặt** `split_wide_boxes`; chạy lại, mong đợi PASS.
- [ ] **Bước 3: Cổng quyết định.** Chạy benchmark thử `maxAspect ∈ {12, 16, 24}` (cờ CLI `--max-line-aspect`, 0 = tắt) trên điều kiện `long_line` và `clear`. CHẤP NHẬN giá trị làm CER `long_line` thấp nhất mà các điều kiện khác không tăng quá 0.5 điểm phần trăm tuyệt đối. Ghi cả ba kết quả vào `ket-qua.md`. Không qua cổng thì dừng và ghi lý do.
- [ ] **Bước 4 (chỉ khi qua cổng): Test Dart lỗi** tương ứng Bước 1 cho `splitWideBoxes`, cộng một test của `VietOcrPhotoTextRecognizer` với runtime giả: một dòng rộng được cắt thành hai mảnh, `recognizeLine` được gọi hai lần, và đầu ra là `"<mảnh 1> <mảnh 2>"`.
- [ ] **Bước 5: Cài đặt Dart** và nối `options.maxLineAspect > 0` vào `recognize` (gọi `splitWideBoxes` sau `extractLineBoxes`). Kiểm tra số liệu parity: hộp Dart và Python trên `test/fixtures/ocr/long_line.png` khác nhau ≤ 2 px.
- [ ] **Bước 6: Chạy bộ kiểm tra đầy đủ, mong đợi PASS.** Nếu qua cổng, đặt giá trị `maxLineAspect` thắng làm mặc định.
- [ ] **Bước 7: Commit:** `feat(ocr): split over-wide lines at ink gaps [OCR-07]`.

## Task 6: Beam search cho bộ giải mã VietOCR

**Files:**
- Modify: `tools/ocr_benchmark_runner.py` (`_recognize_line`), `lib/features/recognition/data/vietocr_onnx_engine.dart` (`recognizeLineDetailed`)
- Create: `lib/features/recognition/data/vietocr_beam_search.dart`, `test/features/recognition/vietocr_beam_search_test.dart`
- Test: `tools/test_ocr_benchmark_runner.py`

**Interfaces:**
- Consumes: `OcrPipelineOptions.beamWidth` (Task 4).
- Produces (Python): `beam_search_decode(score_fn: Callable[[list[int]], np.ndarray], beam_width: int, max_steps: int, sos_id: int, eos_id: int, banned_ids: Collection[int] = (0, 1, 3), length_penalty: float = 0.6) -> list[int]`, `score_fn(prefix)` trả log-xác suất chuẩn hóa (log-softmax) cho token tiếp theo; kết quả bắt đầu bằng `sos_id`, không gồm `eos_id`.
- Produces (Dart): `Future<List<int>> beamSearchDecode({required Future<Float32List> Function(List<int> prefix) nextLogProbs, required int beamWidth, required int maxSteps, required int sosId, required int eosId, Set<int> bannedIds = const {0, 1, 3}, double lengthPenalty = 0.6})`. Điểm hai nhánh bằng nhau: chọn nhánh có token nhỏ hơn (xác định). `beamWidth == 1` cho kết quả giống greedy hiện tại (trừ token bị cấm).

- [ ] **Bước 1: Kiểm tra giao diện decoder.** Mở `assets/models/ocr/vietocr_decoder_fp16.onnx` bằng `onnxruntime` và ghi vào `ket-qua.md` tên và hình dạng đầu vào/ra (đặc biệt trục batch có động không). Chưa cần batch: bản đầu gọi `nextLogProbs` riêng cho từng nhánh.
- [ ] **Bước 2: Test Python và Dart lỗi** dùng cùng kịch bản có sẵn xác suất: từ vựng 8 token (`pad=0, sos=1, eos=2, mask=3, A=4, B=5, C=6, D=7`); sau `[sos]`: `A=0.55, B=0.45`; sau `[sos,A]`: `eos=0.26, C=0.25, D=0.25, B=0.24`; sau `[sos,B]`: `eos=0.9` và phần còn lại chia đều. Khẳng định: `beamWidth=1` → `[1, 4]`; `beamWidth=2` → `[1, 5]`. Thêm: `eos` ngay từ bước đầu → `[1]`; `banned_ids` không bao giờ xuất hiện trong kết quả dù có xác suất cao nhất; hai nhánh bằng điểm cho cùng kết quả qua nhiều lần chạy.
- [ ] **Bước 3: Chạy, mong đợi FAIL. Cài đặt** Python rồi Dart theo chữ ký; trong `_recognize_line` và `recognizeLineDetailed` dùng log-softmax trên hàng logits cuối. Chạy test, mong đợi PASS.
- [ ] **Bước 4: Cổng quyết định.** Chạy benchmark với `beam_width ∈ {1, 3, 5}` (cờ CLI `--beam-width`). CHẤP NHẬN `beam_width` nhỏ nhất làm CER toàn bộ giảm ≥ 0.5 điểm phần trăm tuyệt đối so với 1 VÀ thời gian giải mã trung bình mỗi dòng tăng không quá 3 lần. Ghi số liệu vào `ket-qua.md`. Không qua cổng thì giữ `beamWidth = 1` mặc định, giữ code (tắt) và ghi lý do.
- [ ] **Bước 5: Nối vào `recognizeLineDetailed`** qua `OcrPipelineOptions.beamWidth` (`FlutterVietOcrOnnxRuntime` nhận tham số `int beamWidth = 1`); `LineRecognitionDetails.decodeSteps` tính tổng số lần gọi decoder để telemetry còn đúng. Chạy `flutter test --no-pub`, mong đợi PASS (các test cũ `vietocr_onnx_engine_test.dart` không đổi).
- [ ] **Bước 6: Commit:** `feat(ocr): add beam search decoding behind OcrPipelineOptions [OCR-07]`.

## Task 7: Kiểm thử pipeline thật trên máy ảo Android (không camera)

**Files:**
- Create: `integration_test/ocr_pipeline_test.dart`
- Modify: `pubspec.yaml` (thêm `integration_test: sdk: flutter` vào `dev_dependencies`; khai báo thư mục `test/fixtures/ocr/` làm asset chỉ khi không có cách đọc khác)

**Interfaces:**
- Consumes: fixture và `expected.json` từ Task 2; `VietOcrPhotoTextRecognizer(runtime:, readFileBytes:, options:)`; `computeCer` từ `tools/ocr_metrics.py` được thay bằng hàm Dart tối thiểu trong chính file test nếu chưa có.
- Produces: lệnh `flutter test integration_test -d <emulator id>` chạy `FlutterVietOcrOnnxRuntime` thật trên Android, đọc ảnh qua `rootBundle` bằng tham số `readFileBytes`.

- [ ] **Bước 1: Viết test tích hợp:** với từng fixture, `recognize` trả chuỗi không rỗng; CER so với `expected.json` ≤ 0.5 (ngưỡng rộng, chỉ bắt hỏng hóc; số CER thật lấy từ benchmark desktop); với ảnh trắng 512×256 tạo trong test, `recognize` trả `''` và không ném lỗi.
- [ ] **Bước 2: Khởi động emulator** (`flutter emulators`, `flutter emulators --launch <id>`; báo cáo OCR-02 xác nhận máy này mở được emulator). Chạy `flutter test integration_test -d emulator-5554` (id lấy từ `adb devices`). Mong đợi PASS và log `[VietOcrMetrics]`. Nếu ONNX Runtime không nạp được trên ABI x86_64 của emulator, ghi rõ vào `ket-qua.md` là giới hạn của emulator và dùng AVD arm64 nếu có; không sửa code sản phẩm chỉ vì việc này.
- [ ] **Bước 3: Ghi vào `ket-qua.md`** thời gian emulator với ghi chú "không đại diện cho điện thoại thật".
- [ ] **Bước 4: Commit:** `test(ocr): add emulator integration test for the ONNX pipeline [OCR-07]`.

## Task 8: Bàn giao cho thành viên có điện thoại thật và merge vào `develop`

**Files:**
- Create: `docs/ocr-improvement/ban-giao-test-may-that.md`
- Modify: `docs/kien-truc.md`, `README.md`, `coordination/handoffs/HANDOVER.md`, `coordination/tasks.md`

**Interfaces:**
- Consumes: kết quả `ket-qua.md`, `phieu-viet-tay.md`, cờ `--dart-define=OCR_DESKEW`, `OCR_MAX_LINE_ASPECT`, `OCR_BEAM_WIDTH`.

- [ ] **Bước 1: Viết `ban-giao-test-may-that.md`:** (a) cách chuẩn bị (`setup_ocr_models.py`, cài app bằng `flutter run --dart-define=...`); (b) bảng A/B: mỗi cải tiến chạy hai lần (bật/tắt cờ) trên cùng ảnh; (c) quy trình: viết tay `phieu-viet-tay.md`, chụp vào `datasets/ocr_eval/images/`, điền `manifest.json`, chạy `benchmark_ocr.py --manifest ... --tag real` để lấy CER thật (đây chính là OCR-03); (d) kiểm tra tay các ca: chụp nghiêng, dòng dài, thiếu sáng, vở ô ly, chữ hoa có dấu; (e) mẫu ghi kết quả và thiết bị; (f) các cải tiến không qua cổng thì nói rõ không cần thử.
- [ ] **Bước 2: Cập nhật `docs/kien-truc.md`** cho khớp code (VietOCR ONNX + DBNet + chống nghiêng/cắt dòng nếu bật, ML Kit chỉ là dự phòng) và một dòng trong `README.md` về cờ `--dart-define`.
- [ ] **Bước 3: Chạy kiểm tra cuối:** `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze --no-pub`, `flutter test --no-pub`, bộ Python, và `flutter build apk --debug --split-per-abi` đều đạt (ghi `Chưa chạy` kèm lý do cho bất kỳ lệnh nào không chạy được).
- [ ] **Bước 4: Thêm dòng HANDOVER** (mục Công việc chung) và đổi OCR-07 trong `tasks.md` thành `Chờ review`, ghi rõ "Chưa kiểm chứng trên điện thoại thật".
- [ ] **Bước 5: Merge** `feat/ocr-07-cai-thien-nhan-dien` vào `develop` (`git switch develop; git merge --no-ff feat/ocr-07-cai-thien-nhan-dien`); chưa push khi chưa được người dùng đồng ý.
- [ ] **Bước 6: Commit tài liệu:** `docs(ocr): hand over OCR-07 for real-device validation [OCR-07]`.

---

## Tự rà soát

- **Phủ spec:** mục tiêu đo (Task 1–3), sửa điểm yếu nghiêng/dòng dài/giải mã (Task 4–6), kiểm tra trên emulator (Task 7), bàn giao máy thật và merge `develop` (Task 8). Fine-tune model là non-goal có ghi rõ.
- **Nhất quán kiểu:** `OcrPipelineOptions` (Task 4) được Task 5 và 6 dùng đúng tên trường `maxLineAspect`, `beamWidth`; `vietnamese_char_report` (Task 1) được Task 3 dùng; `split_wide_boxes`/`splitWideBoxes` và `beam_search_decode`/`beamSearchDecode` cùng tên bên Python và Dart.
- **Tỷ lệ:** mỗi task chỉ chốt chữ ký, giá trị và test; thuật toán cụ thể (chiếu hình chiếu, tìm khoảng trống) để người thực thi tự cài.
