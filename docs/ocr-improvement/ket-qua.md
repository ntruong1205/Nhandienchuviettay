# OCR-07 · Kết quả đo OCR (đo gốc và các mốc sau)

> **Cảnh báo quan trọng:** bộ đo là `datasets/ocr_eval/synthetic_vi/` (165 ảnh, 3 nhóm), được **render bằng chữ in (typeset)** từ font máy tính, không phải chữ viết tay. Không có font chữ viết tay nào trên máy này phủ đủ chữ tiếng Việt. Lệnh đếm font ở mục Điều kiện đo. Vì vậy mọi con số CER/WER là **proxy cơ học**, không phải CER chữ viết tay thật. CER thật phải lấy từ ảnh chụp của thành viên 1 (OCR-03).

## Tóm tắt kết quả OCR-07

Trạng thái: **Chờ review.** Mọi con số dưới đây đo trên chữ in tổng hợp hoặc trên ba ảnh chữ in của máy ảo, không đo trên chữ viết tay thật. **Chưa kiểm chứng trên điện thoại thật.** Hai cờ `OCR_DESKEW` và `OCR_BEAM_WIDTH` hiện không có tác dụng trong ứng dụng, nên không cần thử trên điện thoại.

| Thay đổi | Quyết định | Bằng chứng | Trạng thái trên điện thoại thật |
| --- | --- | --- | --- |
| Cắt dòng tại khoảng trống mực (`OCR_MAX_LINE_ASPECT`, mặc định 16, `=0` tắt) | **Bật mặc định** (cổng đạt) | Micro-CER nhóm `long_line` 47.54% → 24.11% (8 ảnh); nhóm `paired` 1.89% không đổi (144 ảnh) | **Chưa kiểm chứng.** Cần A/B `16` so với `0` trên cùng ảnh viết tay thật; có thể thử thêm `12`. **Chưa thống nhất với người test điện thoại (Thành viên 1, OCR-02):** mặc định 16 phải được xác nhận sau A/B, nếu không thì đổi về 0 |
| Chống nghiêng (deskew) | **Tắt, chưa port sang Dart** (cổng không đạt) | `tilt_5` CER 3.38% → 1.19%, nhưng `tilt_2` 0.18% → 1.28% (tăng 1.10 điểm, ngưỡng 0.5) | Không cần thử. `OCR_DESKEW` không có tác dụng trong ứng dụng |
| Beam search (`OCR_BEAM_WIDTH`) | **Tắt, chưa nối vào runtime** (cổng không đạt) | `beam3` CER 4.50% → 4.38% (dưới ngưỡng 0.5 điểm); thời gian giải mã gấp 3.46 lần | Không cần thử. `OCR_BEAM_WIDTH` không có tác dụng trong ứng dụng |
| Bộ đo: ảnh tổng hợp có đáp án, bảng theo nhóm và theo ký tự, chẩn đoán | Dùng để đo (Task 1 đến 3b) | Micro-CER `paired` 1.89%, `long_line` 47.54%, `letters` 83.80% | Chưa có: cần ảnh chữ viết tay thật (OCR-03) |
| Test tích hợp ONNX trên máy ảo (`integration_test/ocr_pipeline_test.dart`) | Đạt 6/6 trên Android 16 (API 36) x86_64 | `clear` 20.00% (cắt cụt, thiếu "đi học sớm."), `tilt_3` 31.73%, `long_line` 1.21% | **Chưa kiểm chứng.** Khởi động nguội có lúc vượt 20 s, khi đó app chuyển sang ML Kit mà không báo lỗi cho người dùng |
| Log `[VietOcrMetrics]` trong ứng dụng | Truyền `onMetrics: logOcrMetrics` trong `lib/main.dart` (commit `e9ebcf5`) | `test/main_wiring_test.dart` 5/5 đạt | **Chưa kiểm chứng.** Dòng log in ở mọi chế độ build |
| Điểm yếu đã biết: decoder dừng sớm (`<eos>`) | Chưa sửa, nguyên nhân chưa xác định | Cùng kiểu cắt cụt trên desktop và máy ảo (`clear`); `beam3` không sửa được; cắt dòng chỉ giảm một phần | Chưa kiểm chứng |

Việc còn lại: đo CER chữ viết tay thật theo `docs/ocr-improvement/ban-giao-test-may-that.md`, đo thời gian khởi động nguội trên điện thoại, và quyết định có giữ `OCR_MAX_LINE_ASPECT=16` mặc định hay không.

## Điều kiện đo

- Bộ ảnh: `python tools/make_vi_coverage_set.py --font-dir C:\Windows\Fonts --seed 7` (165 mục trong `manifest.json`):
  - nhóm `paired`: 24 câu (`PAIRED_SENTENCES`, mỗi câu ≤ 60 ký tự) × 6 điều kiện `clear`, `tilt_2`, `tilt_5`, `dim`, `grid`, `blur` (144 mục). Font chọn theo chỉ số câu, nên 6 ảnh của cùng một câu chỉ khác nhau ở điều kiện;
  - nhóm `long_line`: 8 dòng, mỗi dòng nối 2-3 câu trong cùng 24 câu, ≥ 90 ký tự (8 mục);
  - nhóm `letters`: 13 dòng luyện dấu phủ các chữ còn thiếu (13 mục).
- Đếm font (chạy từ thư mục gốc của repo, PowerShell):

  ```powershell
  $env:PYTHONPATH='tools'; python -c "import json, make_vi_coverage_set as m; f=m.discover_font_files(r'C:\Windows\Fonts'); q,s=m.split_fonts_by_coverage(f); w={e['writer'] for e in json.load(open('datasets/ocr_eval/synthetic_vi/manifest.json', encoding='utf-8'))}; print(len(f), len(q), len(w))"
  ```

  Kết quả: `336 71 24` = số file `.ttf`/`.otf` trong `C:\Windows\Fonts`, số font đạt yêu cầu phủ chữ tiếng Việt (265 font bị bỏ qua), và số `writer` khác nhau trong manifest. Nhóm `long_line` và `letters` dùng font trong 24 font đầu theo cách xây dựng (chỉ số font nhỏ hơn 24).
- Benchmark: `python tools/benchmark_ocr.py --manifest datasets/ocr_eval/synthetic_vi/manifest.json --out-dir out/baseline-paired --tag baseline-paired --warmup 1 --runs 1 --save-overlays` (không `--with-spelling`). Đầu ra thô (không commit, nằm trong `out/`, đã được `.gitignore`): `out/baseline-paired-run.log`, `out/baseline-paired/results_baseline-paired.json`, `out/baseline-paired/report_baseline-paired.md`, `out/baseline-paired/overlays/`.
- Bảng theo nhóm: `python tools/diagnose_ocr_samples.py --results out/baseline-paired/results_baseline-paired.json --manifest datasets/ocr_eval/synthetic_vi/manifest.json --summary` (không cần đặt `PYTHONIOENCODING`). Script dùng `statistics.correlation`, nên cần Python 3.10 trở lên.
- Chẩn đoán (chỉ đọc, không đổi code pipeline): `... --condition clear --worst 10 --traced 3` và `... --condition long_line --worst 8 --traced 3`.
- Phân bố lỗi theo chữ hoa/chữ thường của bản đo cũ: `python tools/diagnose_ocr_samples.py --results out/baseline/results_baseline.json --manifest datasets/ocr_eval/synthetic_vi/manifest.json --deletion-split` (`--manifest` vẫn bắt buộc vì parser yêu cầu, nhưng chế độ này không đọc nó).
- Ngày: 09/12/2026. Nhánh `feat/ocr-07-cai-thien-nhan-dien`.
- Bộ trọng số dùng cho mọi so sánh trước/sau (phải giữ nguyên khi đo lại):

| File | Kích thước (byte) |
| --- | ---: |
| `assets/models/ocr/ch_PP-OCRv4_det_infer.onnx` (DBNet) | 4 745 517 |
| `assets/models/ocr/vietocr_encoder_fp16.onnx` | 56 840 986 |
| `assets/models/ocr/vietocr_decoder_fp16.onnx` | 20 200 927 |
| `assets/models/ocr/vietocr_vocab.txt` | 933 |
| `assets/models/spelling_best_int8.onnx` | 0 (file giữ chỗ, không dùng được) |

- Khởi tạo phiên (ms, lần đo này): det `318.28`, enc `625.97`, dec `1107.33`.
- Chính tả hậu xử lý: **Chưa chạy (không có spelling_best_int8.onnx thật trên máy này)**.
- Cách tính chữ cái: `char_report` chỉ chuẩn hóa NFC. CER/WER dùng `normalize_vi_text`, có đổi vị trí dấu kiểu cũ sang kiểu mới (ví dụ `òa` thành `oà`). Vì vậy bảng theo ký tự có thể ghi nhận là sai những chữ mà CER/WER coi là đúng. Bảng theo ký tự cũng bỏ qua ký tự bị chèn thêm (`vietnamese_char_report` bỏ qua phần chèn), nên chỉ thấy lỗi thay thế và lỗi xóa.

## Đo gốc (bị thay thế: điều kiện lẫn nội dung)

Lần đo đầu trên bộ 259 ảnh cũ (`out/baseline`) **bị thay thế**, vì bộ đó có ba lỗi thiết kế: cùng một chỉ số đổi font giữa các điều kiện (0/37 chỉ số dùng chung font), `long_line` có nội dung khác với các điều kiện còn lại (20/37 chỉ số), và nhóm chữ hoa luyện dấu bị trộn vào các điều kiện thường. Các số dưới đây chỉ giữ để tham chiếu, **không dùng để so sánh điều kiện**:

- Micro-CER 46.63%, Macro-CER 48.36%, Micro-WER 58.17%, khớp hoàn toàn 2.3% (259 mẫu).
- Micro-CER theo điều kiện cũ: blur 45.69%, clear 45.58%, dim 48.69%, grid 46.54%, long_line 54.87%, tilt_2 24.20%, tilt_5 57.00%.
- Phân bố xóa chữ trong bản cũ (`--deletion-split`, 66 mẫu chữ hoa toàn bộ và 193 mẫu khác; khoảng trắng không tính):
  - Trong 66 mẫu có nhãn toàn chữ hoa: 271 ký tự bị xóa, chiếm 5.3% trong số 5 093 ký tự bị xóa (không tính khoảng trắng, gồm cả dấu câu). Chỉ tính chữ cái thì là 247 trên 4 885 (5.1%). Nhãn chữ hoa không chứa chữ thường nên `n`, `h`, `g`, ... không bao giờ xuất hiện ở nhóm này (0 lần).
  - Chữ thường bị xóa nhiều nhất, toàn bộ nằm trong 193 mẫu không phải chữ hoa: `n` 610, `h` 361, `g` 359, `t` 274, `c` 254, `i` 226, `à` 160, `a` 150, `v` 133.
  - Các số này của script (căn chỉnh sau `normalize_vi_text`) khác với bảng nhầm lẫn cũ (`n` 639) vì cách căn chỉnh khác nhau. Bảng cũ không phân theo chữ hoa/thường.

## Đo lại trên bộ ghép cặp

Tổng thể (165 mẫu, 0 lỗi): Micro-CER **13.00%**, Macro-CER 10.62%, Micro-WER 21.23%, khớp hoàn toàn 61.8%, thời gian trung bình **1255.1 ms/ảnh** (median 1160.3, p95 2000.3).

Bảng theo nhóm (đầu ra của `--summary`; nhóm `paired` tách riêng, `long_line` và `letters` báo cáo riêng):

| Điều kiện | N | Micro-CER | Micro-WER | Khớp hoàn toàn | Trung bình ms/ảnh |
| --- | ---: | ---: | ---: | ---: | ---: |
| clear | 24 | 1.64% | 3.08% | 79.2% | 1110 |
| tilt_2 | 24 | 0.18% | 0.77% | 91.7% | 1006 |
| tilt_5 | 24 | 3.38% | 13.85% | 20.8% | 1096 |
| dim | 24 | 1.64% | 2.69% | 79.2% | 1196 |
| grid | 24 | 1.28% | 2.31% | 83.3% | 1295 |
| blur | 24 | 3.19% | 5.00% | 70.8% | 1490 |
| **Tất cả paired** | 144 | **1.89%** | 4.62% | 70.8% | 1199 |
| long_line (riêng) | 8 | 47.54% | 49.02% | 0.0% | 2201 |
| letters (riêng) | 13 | 83.80% | 86.73% | 0.0% | 1298 |

Lưu ý: mỗi điều kiện chỉ có 24 mẫu. Với n = 24, chênh lệch dưới khoảng 2 điểm % CER chưa đủ tin cậy. Ví dụ `tilt_2` (0.18%) thấp hơn `clear` (1.64%) là nhiễu của mẫu nhỏ, không phải bằng chứng rằng nghiêng nhẹ giúp nhận dạng.

### Độ dài nhãn và dự đoán (ký tự sau chuẩn hóa)

| Điều kiện | N | Nhãn TB | Nhãn min-max | Dự đoán TB | Dự đoán min-max | Tỷ lệ TB (dự đoán / nhãn) | r (nhãn, dự đoán) |
| --- | ---: | ---: | --- | ---: | --- | ---: | ---: |
| clear | 24 | 45.7 | 39-55 | 45.5 | 39-55 | 1.00 | 0.92 |
| tilt_2 | 24 | 45.7 | 39-55 | 45.7 | 39-55 | 1.00 | 1.00 |
| tilt_5 | 24 | 45.7 | 39-55 | 45.6 | 39-55 | 1.00 | 1.00 |
| dim | 24 | 45.7 | 39-55 | 45.0 | 38-51 | 0.99 | 0.87 |
| grid | 24 | 45.7 | 39-55 | 45.1 | 39-51 | 0.99 | 0.92 |
| blur | 24 | 45.7 | 39-55 | 46.0 | 39-65 | 1.01 | 0.83 |
| long_line | 8 | 109.4 | 90-137 | 58.9 | 46-75 | 0.54 | 0.96 |

Đây là bằng chứng quyết định về độ dài: mọi dự đoán `long_line` chỉ dài 46-75 ký tự, trong khi nhãn dài 90-137 ký tự. Dự đoán `clear` dài gần đúng bằng nhãn (tỷ lệ 0.99-1.01). Lưu ý: 8 mẫu `long_line` có độ dài nhãn (90-137) cao hơn mọi mẫu paired (39-55).

Số dòng: `line_count` trong results JSON bằng 1 cho **165 / 165** mẫu OK (`--summary` in dòng này), tức mỗi ảnh được phát hiện đúng một hộp.

### Tỷ lệ lỗi dấu và 20 chữ cái yếu nhất (nhóm paired)

- `tone_only_error_rate` (trên các chữ có dấu, sai chỉ vì thanh điệu): **0.92%**
- `diacritic_error_rate` (trên các chữ có dấu, sai dấu hoặc thanh): **1.71%**

Xếp theo recall tăng dần, chỉ tính chữ cái tiếng Việt. Mỗi chữ chỉ có 6-54 lần xuất hiện trong nhóm paired, nên thứ hạng giữa các chữ còn nhiễu:

| Ký tự | Recall | Đúng / Tổng |
| --- | ---: | ---: |
| `ẵ` | 50.0% | 6 / 12 |
| `Ẩ` | 66.7% | 4 / 6 |
| `â` | 77.8% | 14 / 18 |
| `Ô` | 83.3% | 5 / 6 |
| `ô` | 88.9% | 32 / 36 |
| `ặ` | 88.9% | 16 / 18 |
| `ẹ` | 88.9% | 16 / 18 |
| `ồ` | 88.9% | 16 / 18 |
| `ờ` | 89.6% | 43 / 48 |
| `ù` | 91.7% | 11 / 12 |
| `ẩ` | 91.7% | 11 / 12 |
| `ắ` | 91.7% | 11 / 12 |
| `ể` | 91.7% | 11 / 12 |
| `C` | 93.3% | 28 / 30 |
| `ơ` | 93.3% | 28 / 30 |
| `ả` | 93.3% | 28 / 30 |
| `p` | 94.4% | 51 / 54 |
| `è` | 94.4% | 17 / 18 |
| `ậ` | 94.4% | 17 / 18 |
| `ợ` | 94.4% | 17 / 18 |

Top nhầm lẫn trong nhóm paired (chữ cái tiếng Việt): xóa `g` 5, `n` 5, `h` 3, `i` 3, `ô` 3; thay `ẵ` → `ắ` 3 lần; `C` → `c` 2 lần.

## Chẩn đoán (Task 3b, chỉ đọc)

Không sửa code pipeline. Script `tools/diagnose_ocr_samples.py` gọi lại các hàm của runner (`preprocess_page`, `extract_line_boxes`, `prepare_line_tensor`) và một bản sao vòng lặp giải mã tham lam, đã kiểm tra khớp với `_recognize_line` trên mọi dòng được theo dõi.

Nhãn "Phân loại" trong các bảng dưới đây là **đầu ra của script** (`classify_errors`), không sửa tay. Các nhãn:
- `deleted tail`: dự đoán là tiền tố của nhãn, hoặc chỉ thiếu phần cuối.
- `wrong word`: có ký tự bị thay thế, không giải thích được bằng dấu.
- `missing diacritics`: cùng chữ cái sau khi bỏ năm dấu thanh (`strip_tone` không bỏ dấu mũ và dấu trăng), nhưng khác dấu thanh (sai hoặc thiếu dấu thanh).
- `extra text`: dự đoán dài hơn nhãn và có ký tự không có trong nhãn.

### 10 mẫu `clear` tệ nhất

`--worst 10` trả về 10 dòng. Chỉ 5 mẫu `clear` có lỗi (khớp hoàn toàn 19/24); 5 dòng còn lại là khớp hoàn toàn, vì không còn mẫu lỗi nào để đủ 10.

| ID | CER | Nhãn | Dự đoán | Phân loại |
| --- | ---: | --- | --- | --- |
| `clear_006` | 13.3% | Mẹ dặn con ăn đủ rau xanh và đi ngủ đúng giờ. | Mẹ dặn con ăn đủ rau xanh và đi ngủ đúng giủ đúng | wrong word |
| `clear_008` | 10.2% | Cuối tuần, cả nhà đạp xe ra bờ hồ ngắm hoàng hôn. | Cuối tuần, cả nhà đạp xe ra bờ hồ ngắm hoàn. | wrong word |
| `clear_023` | 6.2% | Chú bé ham học, tối nào cũng đọc sách đến khuya. | Chú bé ham học, tối nào cũng đọc sách đến khu | deleted tail |
| `clear_011` | 6.1% | Cô giáo khen những bài viết cẩn thận và sạch đẹp. | Cô giáo khen những bài viết cẩn thận và sạch đ đ | wrong word |
| `clear_019` | 2.3% | Mặt bàn gỗ nhẵn bóng được lau bằng khăn ẩm. | Mặt bàn gỗ nhắn bóng được lau bằng khăn ẩm. | missing diacritics |
| `clear_000` | 0.0% | Hôm nay trời mưa nhỏ, em mang theo ô đi học. | Hôm nay trời mưa nhỏ, em mang theo ô đi học. | exact |
| `clear_001` | 0.0% | Bà ngoại kể chuyện về cánh đồng lúa xanh mướt. | Bà ngoại kể chuyện về cánh đồng lúa xanh mướt. | exact |
| `clear_002` | 0.0% | Thầy dặn chúng em viết chữ đều nét và giữ vở sạch. | Thầy dặn chúng em viết chữ đều nét và giữ vở sạch. | exact |
| `clear_003` | 0.0% | Ở chợ Bến Thành, người bán hàng mời khách mua trái cây. | Ở chợ Bến Thành, người bán hàng mời khách mua trái cây. | exact |
| `clear_004` | 0.0% | Đường phố Hà Nội buổi sáng đông đúc xe cộ. | Đường phố Hà Nội buổi sáng đông đúc xe cộ. | exact |

Phân loại 5 mẫu lỗi: 1 `deleted tail` (`clear_023`), 3 `wrong word` (`clear_006`, `clear_008`, `clear_011`), 1 `missing diacritics` (`clear_019`). Không có ca xóa cả dòng.

### Vết theo dõi pipeline (3 mẫu `clear` tệ nhất có lỗi)

Cột "Số token" là số id được giải mã **kể cả `<sos>`** (script đếm `len(ids)`, `ids` bắt đầu bằng `<sos>`), nên bằng số ký tự dự đoán + 1.

| Mẫu | Số hộp | Hộp (W × H) | targetW (chưa kẹp → kẹp 1024) | Hệ số nén | Số token (gồm `<sos>`) | Ký tự dự đoán / nhãn | Số bước | Dừng do |
| --- | ---: | --- | --- | ---: | ---: | --- | ---: | --- |
| `clear_006` | 1 | 1180 × 66 | 572.1 → 572 | 1.00 | 50 | 49 / 45 | 50 | `<eos>` |
| `clear_008` | 1 | 1169 × 61 | 613.2 → 613 | 1.00 | 45 | 44 / 49 | 45 | `<eos>` |
| `clear_023` | 1 | 941 × 53 | 568.2 → 568 | 1.00 | 46 | 45 / 48 | 46 | `<eos>` |

- Ảnh work: 1280 × 120, 1280 × 122, 1053 × 112. Khung mực (ink) của `clear_023` nằm trong khoảng x 25-931, hộp x 10-951: hộp bao trọn dòng, không bị cắt.
- Overlay (`out/baseline-paired/overlays/`): cả ba ảnh đều có một khung xanh bao trọn dòng. Với `clear_023`, chữ "khuya." nằm trong khung nhưng dự đoán dừng ở "khu". Với `clear_006`, khung bao trọn và lỗi là thêm đoạn lặp "giủ đúng" ở cuối (49 ký tự so với 45), không phải cắt.
- `clear_008` (44 ký tự so với 49) vừa thay chữ ("hoàng" → "hoàn") vừa mất ký tự, nên không phải cắt đơn thuần.

### Vết theo dõi `long_line` (3 mẫu tệ nhất)

| Mẫu | CER | Số hộp | Hộp (W × H) | targetW (chưa kẹp → kẹp) | Hệ số nén | Số token (gồm `<sos>`) | Ký tự dự đoán / nhãn | Dừng do | Phần bị mất |
| --- | ---: | ---: | --- | --- | ---: | ---: | --- | --- | --- |
| `long_line_003` | 56.2% | 1 | 1177 × 37 | 1017.9 → 1018 | 1.00 | 54 | 53 / 96 | `<eos>` | câu thứ 2 hoàn toàn |
| `long_line_006` | 50.4% | 1 | 1155 × 35 | 1056.0 → 1024 | 1.03 | 70 | 69 / 137 | `<eos>` | câu 2 (cắt giữa, dừng sau "được") và câu 3 |
| `long_line_004` | 49.3% | 1 | 1183 × 32 | 1183.0 → 1024 | 1.16 | 70 | 69 / 136 | `<eos>` | cắt giữa câu ở "một c" |

Cả 8 mẫu `long_line` đều được script phân loại là `deleted tail`; `long_line_003` và `long_line_006` có thêm `wrong word`. Trong 3 mẫu được theo dõi, mỗi dòng là một hộp duy nhất bao trọn mực, và decoder dừng bằng `<eos>` sau 54-70 token, còn giới hạn là 128 bước.

### Giả thuyết và bằng chứng

- **(a) Hộp dòng bị cắt hoặc thiếu:** bị loại trên các mẫu được theo dõi. Mỗi dòng có đúng một hộp (`line_count` = 1 cho 165/165 mẫu), và hộp bao trọn khung mực (`long_line_003`: hộp 0-1177, mực 15-1164).
- **(b) Decoder dừng sớm (`<eos>`):** **giả thuyết chính, có bằng chứng.** Trong 6 mẫu được theo dõi, **4 mẫu là cắt cụt thật**: `clear_023` (thiếu "ya.") và `long_line_003`, `long_line_004`, `long_line_006` (thiếu một hoặc hai câu). Hai mẫu clear còn lại không phải cắt cụt: `clear_006` lặp đoạn cuối (49 so với 45 ký tự), `clear_008` vừa thay vừa mất ký tự. Bằng chứng quyết định nằm ở mức toàn nhóm: mọi dự đoán `long_line` (8 mẫu) chỉ dài 46-75 ký tự trong khi nhãn dài 90-137, còn dự đoán `clear` khớp độ dài nhãn (tỷ lệ 0.99-1.01). Các mẫu long_line được theo dõi dừng ở 54-70 token, xa giới hạn 128 bước, nên nguyên nhân không phải chạm giới hạn bước giải mã. **Nguyên nhân cụ thể trong mô hình chưa được xác định.**
- **(c) Kẹp targetW ở 1024:** **không kiểm chứng được.** Hai mẫu bị kẹp trong nhóm được theo dõi (`long_line_004`, `long_line_006`, hệ số nén 1.16 và 1.03) lại thuộc ba nhãn dài nhất (136, 137 và 137 ký tự). Vì vậy kẹp và độ dài bị trùng lặp, không thể tách hai yếu tố này từ dữ liệu hiện có. Mẫu `long_line_003` không bị kẹp (1018) vẫn mất câu thứ 2, nên kẹp không phải điều kiện đủ, nhưng không kết luận được nó có góp phần hay không.
- **Lỗi thay chữ trên mẫu clear** (`clear_006`, `clear_008`, `clear_011`): là lỗi chọn ký tự của decoder (ví dụ `hoàng` → `hoàn`), không phải lỗi phát hiện chữ. Beam search có thể thay đổi các lựa chọn này, nhưng chưa có thí nghiệm nào kiểm chứng.
- Giới hạn: chỉ theo dõi 3 mẫu mỗi nhóm (đúng yêu cầu tối thiểu). Số hộp được kiểm tra cho toàn bộ 165 mẫu qua `line_count` trong results JSON, không phải qua theo dõi từng hộp.

## Xếp hạng điểm yếu và thứ tự Task 4-6

Kết luận đo được: điểm yếu lớn nhất là **dòng dài (`long_line`, 47.54%)**, cao hơn nhóm paired (1.89%) khoảng 25 lần. Quan sát: dự đoán dòng dài ngắn hơn nhãn một nửa (tỷ lệ 0.54). Cơ chế (dừng sớm) có bằng chứng, nhưng nguyên nhân gốc chưa xác định.

- **Nhóm paired, `tilt_5`:** chênh lệch CER là 3.38% so với 1.64% (1.74 điểm %), **dưới ngưỡng nhiễu khoảng 2 điểm ở n = 24**, nên kết luận về CER là **chưa kết luận được**. Tín hiệu mạnh hơn là WER: 13.85% so với 3.08% (chênh 10.8 điểm). Ảnh typeset để lại rất ít khoảng trống cải thiện (clear đã 1.64%), nên một ngưỡng cổng cho chống nghiêng cần được đặt cẩn thận. `blur` 3.19% có chênh lệch CER tương tự và cũng chưa kết luận được.
- `tilt_2` (0.18%) không tệ hơn `clear`, nên không có bằng chứng rằng nghiêng nhẹ là vấn đề.
- Nhóm `letters` (83.80%) gồm dòng luyện dấu chữ hoa, chỉ 13 dòng, là loại đầu vào khác; không dùng nhóm này để xếp Task 4-6 khi chưa có chữ viết tay thật.

Thứ tự đề xuất, **đây là các giả thuyết chưa kiểm chứng**, không phải kết luận:
1. **Task 5 (cắt dòng dài) trước.** Giả thuyết: cắt dòng dài thành đoạn ngắn (khoảng một câu) sẽ loại bỏ hiện tượng dừng sớm trên dòng dài. Cách kiểm tra: đo lại nhóm `long_line` sau khi cắt, kỳ vọng tỷ lệ độ dài dự đoán/nhãn tiến về 1.0 và CER tiến về mức của `clear`. Lý do đặt trước: đây là chênh lệch lớn nhất và có cơ chế được hỗ trợ bởi bằng chứng độ dài. Lưu ý: `clear_023` (48 ký tự, dòng ngắn) cũng dừng sớm, nên hiện tượng không chỉ xảy ra với dòng dài; cắt dòng có thể không đủ.
2. **Task 4 (chống nghiêng) sau.** Giả thuyết: chống nghiêng cải thiện `tilt_5` theo WER. Cách kiểm tra: đo WER của `tilt_5` trước và sau; CER không đủ để kết luận ở n = 24.
3. **Task 6 (beam search) cuối.** Chưa có bằng chứng về việc beam search có sửa được cắt cụt hay không. Ba ca thay chữ trong nhóm clear là ứng viên để kiểm tra, nhưng chưa thử nghiệm. Greedy chọn `<eos>` khi logit của nó cao nhất ở bước đó; beam search giữ nhiều chuỗi và có thể đi theo đường khác, nên kết quả chưa thể suy ra trước.

Các sửa đổi so với bản trước: (1) số "43 font" và "71 font chữ in đạt yêu cầu" trong bản cũ không có lệnh đếm đi kèm; bản này có lệnh đếm đầy đủ (`336 71 24`). (2) Ghi chú cũ "`long_line` có nội dung khác ở 20/37 chỉ số" là đúng với bộ cũ; bộ mới `long_line` là các câu paired nối lại. (3) Ghi chú cũ "phần lớn lỗi xóa nằm trong ảnh chữ hoa" là **sai**: 5.3% ký tự bị xóa (5.1% nếu chỉ tính chữ cái) nằm trong nhãn chữ hoa. (4) Bảng 10 mẫu clear nay có đủ 10 dòng từ script. (5) Mục "mũ" trong ghi chú nhãn đã sửa: nhãn `missing diacritics` chỉ là dấu thanh.

## Chống nghiêng

**Kết quả: cổng KHÔNG đạt.** Không port sang Dart, không bật mặc định. `OcrPipelineOptions.deskew` vẫn `false`. Trong Python, `--deskew` là cờ đo tùy chọn, mặc định tắt.

Thuật toán (`tools/ocr_benchmark_runner.py`, `estimate_skew_degrees`): thu nhỏ khối trung bình về cạnh dài tối đa 400 px; trừ nền bằng trung bình cửa sổ bán kính 12; với mỗi góc trong [-8°, 8°], bước 0.5°, chiếu mực lên trục dọc sau khi xoay và tính phương sai của histogram; chọn góc có phương sai lớn nhất, trả 0.0 khi phương sai không hơn góc 0 ít nhất 5%.

Quy ước dấu: giá trị trả về là góc xoay NGƯỢC chiều kim đồng hồ, theo ảnh hiển thị, để chữ nằm ngang. Manifest ghi `tilt_degrees` là dấu ngược lại (ví dụ `tilt_3.png` ghi -3, ước lượng +3). `rotate_rgb` dùng bicubic, `expand=True`, tô trắng 255. Chỉ xoay khi |góc| >= 0.75. Trong pipeline, xoay ảnh đã đúng hướng trước khi thu nhỏ.

Kiểm thử: RED là `ImportError` vì `estimate_skew_degrees` chưa tồn tại. GREEN: `tools/test_ocr_benchmark_runner.py` 25/25 đạt, gồm: tilt tổng hợp 3° ước lượng 3.0 ± 0.5; trang trắng và nhiễu (seed 5) cho 0.0 và OCR trả chuỗi rỗng; lưới thẳng không bị xoay; góc sau xoay là (255,255,255); `deskew=False` giữ `det_input` khớp sha256 ghi từ mã trước khi có thay đổi.

Cổng đo (cùng manifest `out/gate/manifest-gate.json`, 152 mục, cùng trọng số, cùng `--max-line-aspect 16`, có guard):

```
python tools/benchmark_ocr.py --manifest out/gate/manifest-gate.json --out-dir out/gate/deskew16 --tag gate-deskew16 --warmup 1 --runs 1 --max-line-aspect 16 --deskew
```

Đối chiếu: `out/gate-guard/a16/results_guard-a16.json` (không deskew). Log: `out/gate/run-deskew16.log`. Đầu ra thô không commit.

| Điều kiện | n | CER gốc | CER deskew | Δ CER (điểm) | WER gốc | WER deskew | Δ WER (điểm) | Khớp đúng gốc | Khớp đúng deskew |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| clear | 24 | 1.64 | 1.64 | +0.00 | 3.08 | 3.08 | +0.00 | 19 | 19 |
| **tilt_2** | 24 | 0.18 | 1.28 | **+1.10** | 0.77 | 2.31 | +1.54 | 22 | 19 |
| **tilt_5** | 24 | 3.38 | 1.19 | **-2.19** | 13.85 | 2.31 | -11.54 | 5 | 19 |
| dim | 24 | 1.64 | 1.64 | +0.00 | 2.69 | 2.69 | +0.00 | 19 | 19 |
| grid | 24 | 1.28 | 1.28 | +0.00 | 2.31 | 2.31 | +0.00 | 20 | 20 |
| blur | 24 | 3.19 | 3.19 | +0.00 | 5.00 | 5.00 | +0.00 | 17 | 17 |
| long_line | 8 | 24.11 | 24.11 | +0.00 | 29.41 | 29.41 | +0.00 | 0 | 0 |
| Tất cả | 152 | 4.50 | 4.34 | -0.16 | 7.48 | 6.01 | -1.47 | 102 | 113 |

Tiêu chí: tilt_5 giảm CER và WER (đạt); tilt_2 CER tăng không quá 0.5 điểm (**không đạt**: +1.10); không điều kiện nào khác tăng quá 0.5 điểm (đạt, các điều kiện khác đổi 0.00).

Tilt_2 cụ thể: tổng ký tự lỗi từ 2 lên 14 trên 1096 ký tự tham chiếu. Tăng ở 4 ảnh (`tilt_2_006` +5, `tilt_2_008` +5, `tilt_2_023` +2, `tilt_2_007` +1), giảm ở 1 ảnh (`tilt_2_022` -1). Cả 4 ảnh tăng đều có góc ước lượng đúng dấu và đúng độ lớn. Giả thuyết chưa kiểm chứng: đây là lần nội suy thứ hai (ảnh đã bị xoay khi sinh manifest), làm mờ nét chữ trên ảnh vốn đã đọc gần đúng (0.18%). Lợi ích ở tilt_5 lớn hơn chi phí đó, nhưng không đủ để đáp ứng ràng buộc của tilt_2.

Ước lượng góc (ước lượng so với `-tilt_degrees`):
- tilt_2 (24 ảnh): sai số tuyệt đối trung bình 0.42°, lớn nhất 2.00°; đúng dấu 19, sai dấu 0, ước lượng 0 (không xoay) 5.
- tilt_5 (24 ảnh): sai số tuyệt đối trung bình 0.42°, lớn nhất 5.00°; đúng dấu 22, sai dấu 0, ước lượng 0 (không xoay) 2.
- clear, dim, grid, blur (96 ảnh) và long_line (8 ảnh): xoay 0 ảnh, mọi ước lượng bằng 0.0.

Thời gian thêm, theo `preprocess_ms` ghi trong cùng lần chạy (152 ảnh, so với `out/gate-guard/a16`, một lần chạy, máy có nhiễu): ảnh clear 22.6 → 45.9 ms; trung bình 152 ảnh 25.3 → 65.3 ms; tilt_2 30.7 → 84.9 ms; tilt_5 37.4 → 139.4 ms (gồm cả xoay). Tổng `total_ms` của hai lần chạy không so sánh được: ảnh `clear` không xoay cũng tăng từ 1105 lên 1765 ms, nên chênh lệch đó là nhiễu của máy.

Kết luận có giới hạn:
- Typeset để lại ít chỗ cải thiện: tilt_2 đã 0.18% và clear đã 1.64%. Số liệu này là proxy in sẵn, không phải chữ viết tay.
- n = 24 mỗi điều kiện rất nhiễu. Tilt_2 tăng 12 ký tự lỗi trên 1096 là đủ để đổi tỷ lệ gần 1.1 điểm. Tilt_5 giảm cũng dựa trên cùng cỡ mẫu.
- Không có bằng chứng nào về chữ viết tay thật. Không được kết luận chống nghiêng cải thiện chữ viết tay.
- Ngưỡng xoay cao hơn (ví dụ >= 3°) có thể tránh được regression tilt_2 nhưng chưa thử. Thử nghiệm này nằm ngoài cổng đã định và cần một cổng mới trước khi port.
- Hướng thử chưa làm (ý kiến của người điều phối, không phải kết luận): xoay một lần duy nhất, không nội suy hai lần, để tránh làm hỏng `tilt_2`. `tilt_5` cải thiện mạnh nên có thể đáng thử, nhưng cần một cổng mới và dữ liệu điện thoại thật trước khi làm.

## Cắt dòng dài

Cổng quyết định (`--max-line-aspect`, 0 = tắt). Cùng bộ trọng số ở trên, không đổi. Bộ con 152 mục (nhóm `paired` 144 + `long_line` 8) tạo bằng `out/gate/make_manifest.py`, không commit. Mỗi lần đo chạy:

```
python tools/benchmark_ocr.py --manifest out/gate/manifest-gate.json --out-dir out/gate/a<N> --tag gate-a<N> --warmup 1 --runs 1 --max-line-aspect <N>
```

với N = 0 (đối chứng), 12, 16, 24. Đầu ra thô: `out/gate/a<N>/results_gate-a<N>.json`, `out/gate/run-a<N>.log` (không commit). Đối chiếu: đo `a0` cho cùng nội dung dự đoán như `out/baseline-paired` trên 152/152 mục, nên việc tách `run_image` thành `_recognize_box` không đổi kết quả khi tắt cờ.

Micro-CER (%), tính theo bản ghi trên 152 mục của manifest gate (paired 144 + long_line 8; manifest này không có nhóm letters). Cột Paired = 144 mục paired:

| Cấu hình | clear | tilt_2 | tilt_5 | dim | grid | blur | Paired (144) | long_line (8) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| baseline (bảng trên) | 1.64 | 0.18 | 3.38 | 1.64 | 1.28 | 3.19 | 1.89 | 47.54 |
| a0 (đối chứng, tắt) | 1.64 | 0.18 | 3.38 | 1.64 | 1.28 | 3.19 | 1.89 | 47.54 |
| a12 | 1.64 | **35.31** | 3.38 | 1.64 | 1.28 | 3.19 | 7.74 | 23.54 |
| a16 | 1.64 | 0.18 | 3.38 | 1.64 | 1.28 | 3.19 | 1.89 | 24.11 |
| a24 | 1.64 | 0.18 | 3.38 | 1.64 | 1.28 | 3.19 | 1.89 | 25.60 |
| a16 có guard | 1.64 | 0.18 | 3.38 | 1.64 | 1.28 | 3.19 | 1.89 | 24.11 |
| a12 có guard | 1.64 | 0.18 | 3.38 | 1.64 | 1.28 | 3.19 | 1.89 | 23.54 |

Quyết định: **CHẤP NHẬN maxAspect = 16.**
- **a12 không guard** (đo trước khi có guard): có long_line thấp nhất (23.54%) nhưng `tilt_2` tăng từ 0.18% lên 35.31% (+35.1 điểm), vượt ngưỡng 0.5 điểm, nên bị loại. Nguyên nhân chưa điều tra.
- **a12 có guard**: không đổi dự đoán paired nào so với đối chứng a0; `tilt_2` trở lại 0.18%; paired 1.89%; long_line 23.54%. Guard đã loại chuỗi chạy quá dài (xem mục Giới hạn).
- **Quy tắc cổng và lựa chọn cuối (phán quyết của người điều phối, giữ nguyên văn):**
  > The rule as written ("lowest long_line CER among passing values") would now pick 12 (23.54 vs 24.11, 0.57 pt, on 8 images). The controller keeps maxLineAspect = 16 because the gap is within noise at n=8, and 16 cuts fewer lines on real handwriting (more conservative, a12 splits more lines); the A/B switch `--dart-define=OCR_MAX_LINE_ASPECT=12` lets the phone tester compare. Cost if wrong: ~0.57 pt higher long_line CER on the synthetic set.
- Lưu ý về phán quyết trên: cụm "cuts fewer lines on real handwriting" là suy đoán, chưa đo trên chữ viết tay thật.
- a16 và a24 không làm thay đổi điều kiện paired nào. Trong số đạt cổng, a16 có long_line thấp hơn (24.11% so với 25.60%).
- Lưu ý: long_line chỉ có 8 mẫu, nên 24.11% chưa đủ tin cậy để kết luận; số này là con số đo được, không phải CER chữ viết tay.
- Khoảng cách 0.57 điểm giữa a12 và a16 (cả hai có guard) là 5 lỗi ký tự trên 875 ký tự tham chiếu: `long_line_004` (4 lỗi, CER 2.9% → 0.0%) và `long_line_007` (1 lỗi, 0.7% → 0.0%). Sáu mẫu long_line còn lại và toàn bộ 144 mẫu paired giống hệt nhau. Một lỗi ký tự tương đương khoảng 0.11 điểm, nên chênh lệch này là nhiễu ở cỡ mẫu này.

Độ dài dự đoán so với nhãn, `long_line`, ký tự sau chuẩn hóa:

| Cấu hình | Nhãn TB | Nhãn min-max | Dự đoán TB | Dự đoán min-max | Tỷ lệ của trung bình (dự đoán / nhãn) | CER TB theo mẫu (%) |
| --- | ---: | --- | ---: | --- | ---: | ---: |
| a0 | 109.4 | 90-137 | 58.9 | 46-75 | 0.54 | 47.4 |
| a16 | 109.4 | 90-137 | 86.1 | 50-139 | 0.79 | 27.9 |

Theo từng mẫu với a16 (dự đoán / nhãn, ký tự; CER %):
- `long_line_004`, `006`, `007`: 139 / 136, 139 / 137, 138 / 137; CER 2.9, 2.2, 0.7. Ba mẫu này đã đạt gần đủ độ dài.
- `long_line_005`: 61 / 90; CER 32.2 (trước là 48.9).
- `long_line_000` đến `003`: không đổi so với a0 (50 / 91, 55 / 98, 54 / 90, 53 / 96). Chưa rõ vì sao hộp không được cắt (chưa điều tra).

Kết luận có giới hạn: cắt dòng tại khoảng trống làm tăng độ dài dự đoán (tỷ lệ 0.54 lên 0.79) và giảm CER long_line từ 47.54% xuống 24.11%. Mục tiêu tỷ lệ tiến về 1.0 chưa đạt. Bốn mẫu long_line chưa được cắt vẫn còn ngắn, và chưa rõ nguyên nhân.

### Mặc định và cấu hình

- Ứng dụng Dart: `OcrPipelineOptions.maxLineAspect` mặc định là 16 (cổng đã chấp nhận). Tắt bằng `--dart-define=OCR_MAX_LINE_ASPECT=0`.
- Trình đo Python: mặc định `--max-line-aspect` vẫn là 0 để tái lập baseline. Để đo đúng cấu hình ứng dụng, truyền `--max-line-aspect 16`.
- Bảo vệ đoạn cắt quá nhỏ (guard, cả Python và Dart): vị trí cắt bị kẹp (clamp) vào khoảng [trái + 2 × chiều cao, phải − 2 × chiều cao] của hộp; khoảng trống nằm hoàn toàn ngoài khoảng này bị bỏ qua. Nhờ vậy mỗi mảnh rộng ít nhất 2 × chiều cao hộp. Khoảng trống vẫn được đo trên toàn bộ dải trống liên tục. Hộp có `width <= maxAspect × height` được trả về ngay, không quét cột.
- Đo lại với guard (cùng bộ trọng số, cùng manifest `out/gate/manifest-gate.json`, log `out/gate-guard/run-a16.log`): a16 **giống hệt** bản không có guard trên mọi điều kiện (paired 1.89%, long_line 24.11%, không dự đoán paired nào đổi so với đối chứng a0). Guard không đổi kết quả của bộ đo này ở mức 16. Kết quả cổng không đổi, nên mặc định 16 được giữ.
- a12 đo lại với guard (`out/gate-guard/a12/results_guard-a12.json`, 152 mục, 0 lỗi): Micro-CER clear 1.64, tilt_2 0.18, tilt_5 3.38, dim 1.64, grid 1.28, blur 3.19; paired 1.89; long_line 23.54. Số bước theo ảnh: tối đa 140, trung bình 48.6, 3 ảnh từ 120 trở lên (cùng bộ với a16 có guard).

### Giới hạn

- Sau khi cắt ở 16, CER `long_line` vẫn là 24.11%. Giả thuyết dừng sớm chỉ được giải thích một phần: cắt tại khoảng trống làm dự đoán dài hơn (tỷ lệ 0.54 lên 0.79), nhưng vẫn còn lỗi lớn.
- `long_line_000` đến `003` không bị cắt ở 16 (dự đoán giữ nguyên 50-55 ký tự). Chưa điều tra nguyên nhân.
- `a12` làm hỏng `tilt_2` (0.18% lên 35.31%). Chưa điều tra nguyên nhân.
- Lệch parity Dart/Python (chưa sửa trong Task này, nằm ngoài phạm vi): `cleanDark` của Dart trên `long_line.png` khác Python ở 306 ô (lệch tối đa 169). Nguyên nhân đã xác định ở mức bộ lọc lấy mẫu lại: bước thu nhỏ ảnh gốc 3681x122 về work 1280x42 đã khác (8281 pixel, lệch tối đa 37 so với PIL `BILINEAR`); PIL `BICUBIC` là gần nhất nhưng vẫn khác 2409 pixel, nên chưa tái tạo đúng bộ lọc của Dart. Sửa cần thay đổi tiền xử lý dùng chung cho mọi ảnh, nên để riêng.
- **Chuỗi chạy quá dài (runaway), a12 không có guard.** `tilt_2_007`, `tilt_2_013`, `tilt_2_014` giải mã đúng câu rồi tiếp tục bằng `2.000.000.0000.00000...` cho đến trần 128 bước. Số bước theo ảnh: 172, 171, 176 so với 45, 43, 49 ở a0 (CER 2.7-3.1%). Đây là mẫu lỗi cần có guard. Mức 16 không có ảnh nào chạy quá dài kiểu này trên bộ đo này.
- **Số bước ở a16 (có và không có guard, kết quả giống hệt).** Tối đa 140. Trung bình 48.6 tính trên cả 152 bản ghi; riêng 8 ảnh `long_line` là 87.2. Có 3 ảnh từ 120 trở lên (`long_line_004`, `006`, `007`). Số bước được ghi theo ảnh, tổng các mảnh, nên không biết mảnh nào chạm trần 128. Bằng chứng CER cho thấy không cắt cụt: `long_line_004` dự đoán 139 ký tự so với nhãn 136 (CER 2.9%), không có dấu hiệu bị cắt.
- **Giới hạn mẫu.** Bộ đo chỉ có 8 ảnh `long_line`. Ở 16 không có dự đoán paired nào đổi (ở 12 không guard có 3 đổi; ở 12 có guard không đổi dự đoán paired nào). Không có chữ viết tay thật trong bộ đo. Quyết định bật mặc định dựa trên 8 ảnh `long_line`, nên đây là rủi ro cần kiểm tra thêm.
- **Rủi ro mặc định bật.** Cần kiểm tra trên điện thoại với chữ viết tay thật, so sánh A/B: bật mặc định và tắt bằng `--dart-define=OCR_MAX_LINE_ASPECT=0`. Mặc định 16 dùng chung trên `OcrPipelineOptions` chưa được thống nhất với người test điện thoại (Thành viên 1, OCR-02). Sau A/B phải xác nhận giữ 16, hoặc đổi mặc định về 0 trong `lib/features/recognition/data/ocr_pipeline_options.dart`.
- **Dấu cách thừa và cắt giữa từ ở ranh giới mảnh.** Hai mảnh của một dòng được ghép bằng một dấu cách (`vietocr_photo_text_recognizer.dart`, `pieceTexts.join(' ')`; `_recognize_box` trong `tools/ocr_benchmark_runner.py` nối bằng `" "`). Vì vậy một lần cắt nằm trong từ sẽ thành khoảng trắng hiện ra. Các lỗi đã thấy trong `out/gate/a16/results_gate-a16.json`: `long_line_004` ra `... vắng khách . Giữa ...` (dấu cách thừa trước dấu chấm); `long_line_006` ra `M ặt` (đúng là `Mặt`) và `Ti ong` (đúng là `Trong`); `long_line_007` ra `hiền l ành` (đúng là `hiền lành`). Các lỗi này đã nằm trong CER long_line 24.11%. Trên chữ viết tay, khoảng cách giữa các nét có thể khác chữ in, nên tần suất cắt giữa từ trên chữ viết tay chưa được đo. Không sửa trong Task này.
- Hệ quả trên `long_line.png`: đường cắt thứ nhất khớp Python (387). Đường cắt thứ hai là 778 (Dart) so với 775 (Python), lệch 3 px. Cả hai nằm trong cùng khoảng trống mực (cột work 707-1047), nên ảnh hưởng bị giới hạn bởi quy tắc khoảng trống. Test parity kiểm tra hai bất biến này, không kiểm tra khớp từng pixel.

## Beam search

Bộ đo và điều kiện như mục Cắt dòng dài: `out/gate/manifest-gate.json` (152 mục: paired 144 + long_line 8), `--max-line-aspect 16`, không `--deskew`, cùng trọng số. Mỗi lần đo chạy:

```
python tools/benchmark_ocr.py --manifest out/gate/manifest-gate.json --out-dir out/gate/<tag> --tag gate-<tag> --warmup 1 --runs 1 --max-line-aspect 16 --beam-width <N> [--ban-special]
```

Đầu ra thô: `out/gate/beam1/`, `out/gate/beam1ban/`, `out/gate/beam3/` (không commit). Đối chứng beam1 (greedy cũ) cho 152/152 dự đoán giống hệt `out/gate-guard/a16`.

Micro-CER (%), tính theo bản ghi trên 152 mục của manifest gate (paired 144 + long_line 8; manifest này không có nhóm letters). Cột Paired = 144 mục paired:

| Cấu hình | clear | tilt_2 | tilt_5 | dim | grid | blur | Paired (144) | long_line (8) | Tổng (152) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| beam1 (đối chứng) | 1.64 | 0.18 | 3.38 | 1.64 | 1.28 | 3.19 | 1.89 | 24.11 | **4.50** |
| beam1 + ban_special | 1.64 | 0.18 | 3.38 | 1.64 | 1.28 | 3.19 | 1.89 | 24.11 | **4.50** |
| beam3 | 1.64 | 0.18 | 3.38 | 1.64 | 1.28 | 2.37 | 1.75 | 24.11 | **4.38** |
| beam5 | chưa đo được (xem mục cổng) | | | | | | | | |

Tỷ lệ lỗi khác (tổng 152): WER 7.48 / 7.48 / 7.31 (%); khớp hoàn toàn 67.1 / 67.1 / 67.1 % (102/152).

Thời gian giải mã và số lần gọi decoder:

| Cấu hình | ms/dòng (tổng) | ms/dòng (giai đoạn decoder) | Lần gọi decoder/ảnh, trung bình | Trung vị | Tối đa |
| --- | ---: | ---: | ---: | ---: | ---: |
| beam1 (đối chứng) | 1672.6 | 1205.5 | 48.6 | 45 | 140 |
| beam1 + ban_special | 1413.7 | 1060.7 | 48.6 | 45 | 140 |
| beam3 | 5780.9 | 5475.4 | 215.3 | 148 | 815 |

Số ảnh có từ 120 lần gọi decoder trở lên: 3 (beam1), 3 (beam1 + ban), 146 (beam3). Mỗi lần gọi decoder tốn gần như nhau (24.8 so với 25.4 ms), nên thời gian tăng gần như đúng theo số lần gọi.

Cổng quyết định (Task 6, bước 4):
- **beam3: KHÔNG ĐẠT.** Tiêu chí CER trượt: giảm CER tổng 0.12 điểm (4.50 → 4.38), cần ≥ 0.5. Tiêu chí thời gian cũng trượt theo quy tắc trung bình: ms/dòng trung bình gấp 3.46 lần beam1 (5780.9 / 1672.6) và 4.09 lần beam1 + ban (5780.9 / 1413.7); giai đoạn decoder gấp 4.54 lần. Số liệu khác: trung vị 1582 → 3371 ms (2.13 lần, sẽ đạt nếu chỉ xét trung vị) và p95 2276 → 12912 ms (5.67 lần). Độ nhiễu đo thời gian ước lượng khoảng ±15% (chưa đo lặp lại), không đủ để đổi kết luận 3.46 lần. Kết luận không phụ thuộc thời gian: tiêu chí CER đã trượt độc lập.
- **beam5: chưa đo được.** Lần chạy đầu thoát exit=1 (không có log và không có kết quả); lần sau không ra file kết quả. Loại bằng suy luận từ chi phí beam3: beam5 gọi decoder nhiều hơn beam3 (tối đa 5 nhánh mỗi bước so với 3), nên chi phí vượt giới hạn 3 lần. Đây không phải số đo đầy đủ.
- **Kết luận: không qua cổng.** `OcrPipelineOptions.beamWidth` giữ mặc định 1. Không nối beam search vào `FlutterVietOcrOnnxRuntime`. Code beam search (Python và Dart) vẫn có, không được bật mặc định. Biến `--dart-define=OCR_BEAM_WIDTH` hiện chưa có tác dụng trong runtime.

Ảnh hưởng của `ban_special`: beam1 và beam1 + ban cho 152/152 dự đoán và 152/152 số lần gọi decoder giống nhau. Chỉ quan sát được như vậy. `decode_token_ids` bỏ pad, sos và mask khi ghép chuỗi, nên đầu ra giống nhau không chứng minh greedy chưa từng chọn các token đó.

`long_line` (dự đoán / nhãn, ký tự):
- beam1: 50/91, 55/98, 54/90, 53/96, 139/136, 61/90, 139/137, 138/137. Tổng ký tự dự đoán / tổng nhãn = 689/875 = 0.79 (tỷ lệ micro). Trung bình của tỷ lệ từng mẫu = 0.75 (tỷ lệ macro). CER theo mẫu: 45.1, 43.9, 40.0, 56.2, 2.9, 32.2, 2.2, 0.7.
- beam3: giống beam1 ở 7/8 mẫu. Ở `long_line_007` beam1 chèn dấu cách (`l ành`), beam3 bỏ mất chữ `l` (`ành`). Cả hai đều là đúng 1 lỗi ký tự (CER 0.73%), nên chỉ khác về độ dài (138 so với 136). CER long_line không đổi: 24.11%.
- Beam không sửa được nguyên nhân dự đoán ngắn ở bốn mẫu `long_line_000` đến `003`. Nguyên nhân dừng sớm (early-`<eos>`) vẫn chưa được xác định.

Giới hạn:
- Bộ đo là chữ in tổng hợp (paired 24 câu, long_line 8 mẫu). Đây không phải CER chữ viết tay. Không rút ra kết luận nào về chữ viết tay.
- Toàn bộ mức giảm 0.12 điểm của beam3 đến từ một ảnh: `blur_006`, CER 22.22% → 2.22% (10 → 1 lỗi ký tự). Chỉ có `blur_006` và `long_line_007` khác beam1. Tổng số lỗi ký tự 335 → 326 chính là chênh lệch của `blur_006`. Đó là biến động trên một ảnh, không phải cải thiện chung.
- Thời gian đo trên máy dùng chung với các tiến trình khác, nên ms/dòng chỉ định hướng. Kết luận không phụ thuộc vào thời gian: beam3 đã trượt tiêu chí CER, và số lần gọi decoder tăng gấp 4.4 lần.

## Giao diện decoder

Đo bằng `onnxruntime` 1.31.0 trên `assets/models/ocr/vietocr_decoder_fp16.onnx` và encoder cùng thư mục, một ảnh dòng ngẫu nhiên (1x3x32x200) qua encoder để có `memory` thật:

```
python -c "import numpy as np, onnxruntime as ort; d=ort.InferenceSession('assets/models/ocr/vietocr_decoder_fp16.onnx', providers=['CPUExecutionProvider']); e=ort.InferenceSession('assets/models/ocr/vietocr_encoder_fp16.onnx', providers=['CPUExecutionProvider']); [print(i.name,i.type,i.shape) for i in d.get_inputs()+d.get_outputs()]"
```

| Tên | Kiểu | Hình dạng | Trục động |
| --- | --- | --- | --- |
| `tokens` (đầu vào) | int64 | `[seq_len_tgt, batch]` | có: `seq_len_tgt`, `batch` |
| `memory` (đầu vào) | float32 | `[seq_len_src, batch, 256]` | có: `seq_len_src`, `batch` |
| `logits` (đầu ra) | float32 | `[batch, 233]` | có: `batch` |

- Đầu ra chỉ có vị trí cuối cùng (không có trục độ dài), nên không cần cắt. Logit chưa chuẩn hóa: cần log-softmax.
- Batch động: chạy được với batch 2 (`memory` và `tokens` ghép đôi), hai hàng đầu ra bằng nhau khi đầu vào bằng nhau.
- Encoder: đầu vào `image` float32 `[batch, 3, 32, width]`, đầu ra `memory` float32 `[seq_len, batch, 256]`.
- Mã hiện tại (`_recognize_line`) gọi decoder với toàn bộ tiền tố mỗi bước (không có KV cache), và đọc `reshape(-1, 233)[-1]`.

## Emulator

Ngày: 09/12/2026. Nhánh `feat/ocr-07-cai-thien-nhan-dien`. Mã kiểm thử: `integration_test/ocr_pipeline_test.dart`. Lệnh chạy: `flutter test integration_test --no-pub -d emulator-5554`.

**Không đại diện cho điện thoại thật.** Máy ảo x86_64 chạy ONNX Runtime trên CPU. Chỉ có ba fixture chữ in (typeset), không phải chữ viết tay, và các thời gian dưới đây là số đo đơn lẻ, không phải benchmark.

### Rủi ro trên điện thoại thật (đọc trước)

Ngưỡng khởi tạo phiên của sản phẩm là 20 s (`vietocr_onnx_engine.dart`, `_createSession`, `.timeout(sessionInitTimeout)`, khoảng dòng 191). `lib/main.dart` gắn `MlKitPhotoTextRecognizer` làm fallback, và `VietOcrPhotoTextRecognizer` chuyển sang ML Kit khi gặp BẤT KỲ lỗi nào (`vietocr_photo_text_recognizer.dart`, khoảng dòng 185-190). Trên máy ảo x86_64, lần khởi động nguội đã vượt 20 s một lần (run3, log có `Falling back due to error`; trong test không có ML Kit nên lỗi được ném ra), và `clear` ở run4 mất 23.7 s tổng cộng.

Hệ quả: trên điện thoại thật, nếu một lần khởi động nguội vượt 20 s, OCR sẽ CHUYỂN SANG ML KIT MÀ KHÔNG BÁO LỖI cho người dùng. Người phụ trách phải đo thời gian khởi tạo nguội trên điện thoại thật và theo dõi dòng log `[VietOcr] Falling back due to error` (`vietocr_photo_text_recognizer.dart`, khoảng dòng 186) trước khi tin kết quả. Trong bản debug (`flutter run`), app đã in `[VietOcrMetrics]` qua nhánh `kDebugMode` của `VietOcrPhotoTextRecognizer`. Bản release và profile không in cho đến khi `lib/main.dart` truyền `onMetrics: logOcrMetrics` (commit `e9ebcf5`). Sau commit này, dòng log in ở mọi chế độ build. Chưa kiểm chứng trên điện thoại thật. Test đặt `sessionInitTimeout` 2 phút để đo pipeline, nên khác với mặc định của sản phẩm. Kết quả test không chứng minh điều gì về mặc định 20 s.

### Máy ảo

- AVD x86_64 API 36 cục bộ, Android 16 (API 36), ABI `x86_64`, image google_apis (theo ghi chép của người chạy). Máy này không có AVD arm64 nên không thử được arm64.
- Khởi động: `sys.boot_completed=1` sau khoảng 140 s (theo ghi chép của người chạy).

### Sự cố cài đặt (run1)

- Lần chạy đầu thất bại ở bước cài APK. Log (`task-7-run.log`) chỉ có dòng `adb.exe: failed to install ...:` với lý do rỗng. Theo ghi chép của người chạy, `pm install` báo `NullPointerException` tại `StorageManager.getVolumes()` trong system server của máy ảo, và `/data` còn trống 4.7 GB. Đây là lỗi của máy ảo, không phải của ứng dụng.
- Khởi động lại máy ảo (`adb reboot`, khoảng 70 s theo ghi chép của người chạy) rồi cài được. Không sửa code sản phẩm. Run1 không chạy test nào.

### Các lần chạy

| Run | Log | Kết quả | Ghi chú |
| --- | --- | --- | --- |
| run1 | `task-7-run.log` | Lỗi cài đặt | Không chạy test |
| run2 | `task-7-run2.log` | `All tests passed!` (3 test, trước đợt sửa) | CER: clear 20.00%, tilt_3 31.73%, long_line 1.21%. Thời gian: clear 24 829 ms, tilt_3 11 526 ms, long_line 9 120 ms |
| run3 | `task-7-run3.log` | Thất bại: `clear` gặp `TimeoutException after 0:00:20.000000` khi nạp encoder | `tilt_3` và `long_line` qua: CER 31.73% và 1.21%, wall 16 362 ms và 8 286 ms. Không in được CER của `clear` |
| run4 | `task-7-run4.log` | `All tests passed!` (6 test, `real 2m6.853s`) | Là nguồn của bảng thời gian bên dưới. CER giống run2 và run3 ở chỗ so sánh được |

Run4 là lần chạy có `sessionInitTimeout` 2 phút. Bảng thời gian dưới đây chỉ lấy từ run4. Run2 là lần chạy đầu tiên đạt, trước đợt sửa, và có CER giống hệt.

| Ảnh | Wall-clock (run4) | CER (run4) | `[VietOcrMetrics]` total / lines / steps (run4) |
| --- | ---: | ---: | --- |
| `clear.png` | 23 775 ms | 20.00% | 23 763 ms / 1 / 49 |
| `tilt_3.png` | 5 967 ms | 31.73% | 5 956 ms / 3 / 137 |
| `long_line.png` | 8 253 ms | 1.21% | 8 253 ms / 1 / 168 |
| trắng 512×256 (sinh trong test) | không đo riêng | `''`, không ném lỗi | 273 ms / 0 / 0 |

Dòng log nguyên văn (run4):

```
[VietOcrMetrics] total=23763ms pre=3055ms det=1994ms box=437ms enc=524ms dec=2457ms rec=18275ms lines=1 steps=49 fallback=false
[VietOcrMetrics] total=5956ms pre=293ms det=74ms box=10ms enc=607ms dec=4944ms rec=5579ms lines=3 steps=137 fallback=false
[VietOcrMetrics] total=8253ms pre=134ms det=47ms box=0ms enc=1030ms dec=7002ms rec=8070ms lines=1 steps=168 fallback=false
[VietOcrMetrics] total=273ms pre=132ms det=139ms box=1ms enc=0ms dec=0ms rec=0ms lines=0 steps=0 fallback=false
```

### So sánh cùng ảnh với desktop

Desktop: controller chạy `python tools/benchmark_ocr.py --manifest test/fixtures/ocr/expected.json --out-dir out/fixture-check --tag fx --warmup 1 --runs 1 --max-line-aspect 16` (thư mục `out/` đã bị git ignore, không commit).

| Ảnh | CER máy ảo | CER desktop | Desktop (cùng ảnh) | Máy ảo |
| --- | ---: | ---: | --- | --- |
| `clear` | 20.00% | 20.00% | cắt cụt: 49 bước, cùng chuỗi cắt với máy ảo | cắt cụt: 49 bước |
| `tilt_3` | 31.73% | 38.46% | cắt cụt: 65 ký tự, 2 dòng, 66 bước | quá dài: 136 ký tự, 3 dòng, 137 bước, lặp "lúa xanh mướt và" qua chỗ ngắt dòng |
| `long_line` | 1.21% | 1.82% | gần giống | gần giống, thiếu một ký tự "è" (quê è, nơi): 167 so với 168 ký tự, 168 so với 169 bước |
| micro | không tính | 16.72% | | |

Trên cùng ba ảnh này, máy ảo không kém hơn desktop về CER trên ba ảnh này (một lần chạy); hai bên lỗi theo kiểu khác nhau nên CER thấp hơn của máy ảo một phần là do độ dài. Con số "gấp khoảng 12 lần" so với CER micro 1.64% của `clear` ở mục Đo lại trên bộ ghép cặp là so với bộ đo tổng hợp khác (bộ 165 ảnh tổng hợp khác), không phải so với ba ảnh này.

### Kết quả và giới hạn

- `clear`: cả hai đều bị CẮT, đầu ra giống nhau ("Hôm nay trời mưa nhỏ, em mang theo áo khoác và ô", thiếu "đi học sớm."). 49 bước giải mã, CER 20.00% = 12 phép sửa / 60 ký tự. Desktop cho cùng chuỗi cắt này nên đây là điểm yếu dừng sớm (early-`<eos>`) đã biết (xem ghi chú early-`<eos>` trong mục Beam search, dòng 344), không phải hồi quy của Dart hay của máy ảo.
- `tilt_3`: hai bên đều thất bại theo hai kiểu khác nhau. Máy ảo đọc QUÁ DÀI (136 ký tự, 3 dòng, một cụm bị lặp qua chỗ ngắt dòng). Desktop CẮT CỤT (65 ký tự, 2 dòng). Nguyên nhân chưa được điều tra. Giả thuyết chưa kiểm chứng: khoảng lệch khoảng 3 px giữa bộ cắt/resampler của Dart và Python. Không nên coi giả thuyết này là đã xác nhận.
- `long_line`: gần giống desktop, khác một ký tự "è" (thiếu trên máy ảo).
- Các ảnh này là chữ in (typeset), dùng font `Candara` (tên font, không phải tên người viết). Không đại diện cho chữ viết tay hay điện thoại.
- CER trong test là hàm `computeCer` riêng của file test (Levenshtein theo rune, NFC, cắt và gộp khoảng trắng). Hàm này KHÁC `tools/ocr_metrics.py`: không chuẩn hóa kiểu đặt dấu thanh cũ/mới, và khi tham chiếu rỗng thì trả về số phép sửa.
- Test đặt `sessionInitTimeout` 2 phút thay cho mặc định 20 s của sản phẩm (xem mục rủi ro ở trên).

### Vì sao ảnh được khai báo làm asset

- Test chạy bên trong ứng dụng trên máy ảo, nên ảnh và `expected.json` phải nằm trong bundle để `rootBundle` đọc được. Cách khác là `adb push` vào bộ nhớ của app rồi đọc theo đường dẫn file. Cách này cần đường dẫn lưu trữ và quyền truy cập, và chưa được thử.
- `rootBundle` qua tham số `readFileBytes` là cách chuẩn của Flutter. Chi phí: khoảng 129 KB (128 598 byte) có trong mọi bản build, kể cả release. Người review cần quyết định có chuyển khai báo này sang một flavor chỉ dành cho debug hay không.

## Camera trực tiếp

- Gói `camera` 0.12.2 (kéo theo `camera_android_camerax` 0.7.6+4, `camera_avfoundation` 0.11.1, `camera_platform_interface` 2.15.1, `camera_web` 0.3.6, `stream_transform` 2.1.2). Thêm bằng `flutter pub add camera`: `dart pub add` không có cờ `--no-pub`. `pubspec.lock` chỉ thêm dòng.
- Quyền: `android.permission.CAMERA` trong `AndroidManifest.xml`.
- minSdk: không đổi, vẫn là `max(flutter.minSdkVersion, 21)`. Giá trị 24 được đọc từ mặc định của Flutter SDK (`flutter.minSdkVersion = 24` trong `packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt`), không đo trên máy. `camera_android_camerax` cần minSdk 23, nên yêu cầu được đáp ứng nếu giá trị 24 đúng.
- Build: `flutter build apk --debug --split-per-abi --android-skip-build-dependency-validation` thành công (exit 0), ra `app-armeabi-v7a-debug.apk`, `app-arm64-v8a-debug.apk`, `app-x86_64-debug.apk`. Cờ bỏ qua làm Flutter không chạy `DependencyVersionChecker`, nên các kiểm tra AGP và minSdk không được thực hiện trong lần build này. Không sửa Gradle/AGP.
- Kiểm thử: `flutter test --no-pub` 159 test đạt, gồm 14 test mới của màn quét (nguồn camera giả) và `CameraLiveSource` (hàm chuyển khung và xoá ảnh chụp).
- iOS: chưa hỗ trợ. `ios/Runner/Info.plist` chưa có `NSCameraUsageDescription`, nên chưa mở camera trên iOS.
- Ảnh chụp: plugin ghi mỗi lần chụp vào thư mục cache. Mỗi lần chụp thành công xoá ảnh trước đó (best-effort); ảnh cuối cùng được xoá khi giải phóng nguồn.
- Hiệu năng (chưa đo): plugin chuyển mọi khung hình sang Dart trước khi bộ giới hạn 6 khung/giây bỏ bớt, nên có thể giật trên máy thật.
- Chưa kiểm chứng trên điện thoại thật: chất lượng ảnh chụp, thời gian dừng và bật lại luồng khi chụp, độ trễ quét và nóng máy.

### Vòng sửa cuối (OCR-08, trước khi bàn giao)

- **Rời màn không hủy OCR đang chạy (đã biết, trái mục tiêu của kế hoạch).** Rời màn quét trực tiếp, hoặc đưa app xuống nền khi đang đọc, không hủy lần nhận dạng đang chạy. Lần đó chạy nốt ở nền và kết quả bị bỏ. Kế hoạch đặt mục tiêu "không còn OCR chạy ngầm". Từ commit `270afc8`, `SerializedPhotoTextRecognizer` xếp hàng mọi lần nhận dạng của màn (chụp ảnh và quét trực tiếp), nên lần chụp hoặc quét sau chỉ bắt đầu khi lần cũ đã xong. Hủy thật, tức kiểm tra giữa các dòng bên trong `VietOcrPhotoTextRecognizer.recognize`, là việc tiếp theo. Chưa kiểm chứng trên điện thoại thật.
- **Ảnh JPEG bị rò (đã sửa).** Nếu lần chụp hoàn tất sau khi nguồn camera đã giải phóng, `CameraLiveSource.recordCapture` xoá ảnh đó và ném `StateError` (commit `14ea29d`). Test đơn vị chỉ gọi nhánh này sau `dispose`; không tái hiện được đua thật trên camera.
- **Hành vi sau khi quét xong (đã đọc từ mã).** Khi đã có chữ, trạng thái là `showing`, nhãn trên màn trống; nhãn "Giữ yên máy để quét" không còn hiện. Khi cảnh đứng yên, màn không quét lại. Sau 30 giây không đổi cảnh, trạng thái thành tạm dừng với nhãn "Đã tạm dừng, chạm để quét tiếp"; chạm khung camera lúc đó mới quét lại. Nếu cảnh đổi và đứng yên, màn tự quét lại.
- **Vấn đề đã biết, chưa sửa:**
  - `capture()` của plugin camera và đường dự phòng ML Kit không có thời gian chờ. Nếu một lần bị treo, màn quét trực tiếp kẹt ở "Đang đọc…" tới khi rời màn.
  - Plugin camera khai báo `RECORD_AUDIO` và `WRITE_EXTERNAL_STORAGE` (tối đa SDK 28), và manifest gộp của app có cả hai dù app không ghi âm. Cân nhắc `tools:node="remove"` trước khi phát hành lên Play.
  - `// ignore: deprecated_member_use` có ở `capture_mode_sheet.dart`, `live_scan_page.dart` và `translation_views.dart`, che cảnh báo deprecation của `package:flutter/material.dart` trong cơ sở 16 cảnh báo. Việc gỡ là việc để làm sau.
  - Ảnh tạm do `DocumentScannerPhotoSource` và `ImagePickerPhotoSource` trả về không bị code của app xoá (đọc mã).
- Kiểm thử vòng sửa: `flutter test --no-pub` 236 đạt, gồm test đơn vị `SerializedPhotoTextRecognizer` (FIFO, lỗi không chặn lần sau), widget test chụp ảnh chờ lần quét trực tiếp còn đang chạy, và test `recordCapture`. `dart format` 0 đổi. `flutter analyze --no-pub`: 16 info `deprecated_member_use`, đúng cơ sở, 0 mới. Chưa chạy Android cho thay đổi này; chưa kiểm chứng trên điện thoại thật.

### Dịch

- Gói `google_mlkit_translation` 1.0.3, thêm bằng `flutter pub add` (`pubspec.yaml`: `^1.0.3`). Gói này dùng cùng `google_mlkit_commons` 1.0.3 với `google_mlkit_text_recognition` và `google_mlkit_document_scanner`, nên không có xung đột phiên bản.
- minSdk: gói khai báo `minSdk = 21` và thư viện `com.google.mlkit:translate:17.0.3` (đọc từ `android/build.gradle` của gói). App đặt `max(flutter.minSdkVersion, 21)`, nên cấu hình Gradle không đổi.
- Mô hình: lần dịch đầu tiên cần tải hai mô hình, tiếng Việt và tiếng Anh. Kích thước chưa kiểm chứng: tài liệu gói không ghi kích thước, và app không hiện con số nào. `downloadModel` mặc định chỉ tải qua Wi-Fi trên Android (`isWifiRequired: true`; tài liệu gói ghi "enforced on Android only"); giữ mặc định này để không tải qua dữ liệu di động khi chưa có sự đồng ý.
- Thông báo: mọi lỗi tải mô hình (thiếu Wi-Fi, không có mạng, hoặc lỗi khác) đều hiện cùng một dòng: "Cần Wi-Fi lần đầu để tải mô hình dịch (tiếng Việt và tiếng Anh)." Dòng này không chỉ dành cho trường hợp thiếu Wi-Fi.
- Ngôn ngữ: hai hằng số `kTranslationSourceLanguage` (tiếng Việt) và `kTranslationTargetLanguage` (tiếng Anh) trong `lib/features/translation/data/ml_kit_text_translator.dart`. Đây là giả định A1, chưa được xác nhận.
- Vòng đời: `MlKitTextTranslator` được tạo trong `HandwritingOcrDependencies.production()` và sống suốt vòng đời ứng dụng. `dispose()` chưa được gọi ở production, nên bộ dịch gốc không được đóng khi người dùng rời màn. Sau `dispose()` mọi lần dịch đều thất bại và không mở lại điểm nối; lần dịch đang chạy khi dispose không dùng điểm nối và không mở điểm nối mới.
- Vị trí công tắc: công tắc "Dịch sang tiếng Anh" và bản dịch nằm trên thẻ, ngoài phần thu gọn "Văn bản OCR gốc", nên dùng được khi thẻ đang thu gọn. Văn bản OCR gốc vẫn chỉ hiện khi mở thẻ "Văn bản OCR gốc" (không đổi).
- Build: `flutter build apk --debug --split-per-abi --android-skip-build-dependency-validation` thành công (exit 0), ra `app-armeabi-v7a-debug.apk`, `app-arm64-v8a-debug.apk`, `app-x86_64-debug.apk`. Cờ bỏ qua làm Flutter không chạy `DependencyVersionChecker`, nên kiểm tra AGP và minSdk không được thực hiện trong lần build này. Không sửa Gradle/AGP. Vòng sửa sau build không đổi lời gọi plugin (vẫn `downloadModel` với mặc định Wi-Fi), nên không build lại.
- Kiểm thử: `flutter test --no-pub` 228 test đạt, gồm test quyết định của `MlKitTextTranslator` qua điểm nối giả (kể cả dịch đồng thời và dispose), test trạng thái dịch, widget test cho công tắc và bản dịch trên màn quét và thẻ OCR gốc, và test const của `HandwritingOcrDependencies`.
- Chưa kiểm chứng trên điện thoại thật: plugin ML Kit thật (tải mô hình, dịch, báo lỗi mạng) chưa được chạy trên thiết bị. Kiểm tra thủ công ở Task 8.

### Chạy thử trên emulator (OCR-08)

Ngày: 09/12/2026. Nhánh `feat/ocr-08-camera-truc-tiep`, HEAD `d029039` khi chạy. Máy: AVD x86_64 API 36 cục bộ, model `sdk_gphone64_x86_64`, Android 16 (API 36), ABI `x86_64`. Khởi động lạnh (`-no-snapshot-load`) với GPU phần mềm (`-gpu swiftshader_indirect`). Máy ảo có Wi-Fi và mạng di động trong netstats.

**Không đại diện cho điện thoại thật.** Camera ảo chỉ có cảnh tổng hợp, không có chữ viết tay; các số thời gian là số đo đơn lẻ trên CPU x86 ảo, không phải benchmark.

Ghi chú về môi trường: với GPU mặc định của máy ảo, giao diện treo ("System UI isn't responding", đóng bằng Escape), sau đó app hiện "OCR chữ viết tay isn't responding" (`Input dispatching timed out`, không có cửa sổ focus) và màn hình đen sau khi mở lại app. Khởi động lại máy ảo với `-gpu swiftshader_indirect -no-snapshot-load` thì hết. Nguyên nhân chưa xác định chắc chắn; không thấy lỗi nào trong mã app ở các lần chạy này.

| Bước | Kết quả | Số liệu / ghi chú |
| --- | --- | --- |
| Nút camera mở bảng chọn "Chụp ảnh" / "Quét trực tiếp" | Đạt | Ảnh chụp màn hình, đã đọc bằng mắt |
| Chọn "Quét trực tiếp": xem trước và "Giữ yên máy để quét" | Đạt | Camera mở sau khoảng 0,5 s (`CXCP: Opened CameraId-1 in 485 ms`) |
| Hộp thoại quyền thật, chọn "Không cho phép" | Không thao tác được | Hộp thoại hiện đúng ("Allow OCR chữ viết tay to take pictures and record video?"), nhưng chạm, phím và Back không nhận (`InputDispatcher ... BLOCK_UNTRUSTED ... touchableRegion=<empty>`). Đóng bằng `am force-stop com.google.android.permissioncontroller`, kết quả là quyền bị từ chối |
| Sau khi từ chối: "Chưa cấp quyền camera. Hãy cấp quyền trong Cài đặt rồi thử lại." | Đạt | Có nút "Thử lại" và "Quay lại". Trong 5 s sau không có hộp thoại quyền hiện lại tự động |
| "Thử lại" sau khi cấp quyền bằng `pm grant` | Đạt | Xem trước hiện trong vài giây; lệnh cấp quyền là đường tắt của máy ảo, không đi qua hộp thoại |
| Quét lần đầu (`[VietOcrMetrics]`) | Đạt, không fallback | `total=18709ms pre=2726ms det=2804ms box=57ms enc=1538ms dec=1271ms rec=13120ms lines=2 steps=4 fallback=false`. Hiện văn bản "an" (từ cảnh tổng hợp). Từ khung đầu tiên đến khi có chữ khoảng 22 s, gồm cả nạp phiên |
| Quét lại khi cảnh không đổi | Quan sát: không quét lại | Cảnh tổng hợp đứng yên sau lần quét đầu, không có lần quét thứ hai trong khoảng 30 s. Theo thiết kế, chỉ quét lại khi khung đổi quá ngưỡng 12 so với khung lúc chụp. Chưa thử đổi cảnh |
| Bật "Dịch sang tiếng Anh" (có mạng) | Đạt | "Đang dịch…" khoảng 40 s, rồi "Bản dịch: an". Log ML Kit: `Instantiating UniformModel for language=en`. Thời gian tải model lần đầu chưa tách riêng |
| Bật dịch khi không có mạng | Chưa đo | Chưa thực hiện; cần xóa dữ liệu app và tắt mạng để thấy "Cần Wi-Fi lần đầu..." |
| Đưa app xuống nền rồi quay lại | Đạt | Camera ngắt lúc 23:31:17 (`Disconnecting VirtualCamera-1`, khi xuống nền); mở lại 23:31:21; quét xong `total=1939ms lines=1 steps=1` lúc 23:31:25 |
| Rời màn rồi mở lại ngay (đua mở lại) | Không thấy lỗi (1 lần) | Ngắt camera 23:31:35,99, mở lại 23:31:38,47, quét `total=2278ms lines=2 steps=4 fallback=false`. Không có `CameraException` trong log |
| Trạng thái công tắc dịch sau khi mở lại màn | Tắt lại | Công tắc không giữ trạng thái khi mở lại màn (quan sát) |
| `flutter test integration_test --no-pub -d emulator-5554` (OCR-07, 6 test) | Lần đầu không chạy được; lần chạy lại đạt 6/6 | Lần 1: Gradle lỗi khoá file trên Windows (`Failed to create MD5 hash ... being used by another process`). Lần 2: build và cài được, app mở và đóng trong khoảng 8 s (23:36:53 đến 23:37:01, logcat không có `FATAL` hay `AndroidRuntime`), rồi `Connection closed before test suite loaded`. Nguyên nhân của hai lần lỗi chưa xác định; nghi do máy ảo không ổn định, chưa kiểm chứng. Lần chạy lại của một người điều tra khác, `flutter test integration_test --no-pub -d emulator-5554` KHÔNG kèm `--android-skip-build-dependency-validation` (Flutter 3.50.1 từ chối cờ này với `flutter test`), emulator khởi động với `-gpu swiftshader_indirect`: 6/6 đạt, thoát 0, 23:41–23:42 ngày 09/12/2026, AVD x86_64 API 36. Trong lúc harness gỡ cài đặt sau test có một NPE của system_server (lỗi của máy ảo, không phải của app). Log lần chạy lại không nằm trong repo |

Chưa kiểm chứng trên emulator: chữ viết tay thật qua camera (cảnh ảo không có chữ), thời gian và nóng máy thật, bản dịch chất lượng, nhiều dòng thật, và hộp thoại quyền bằng thao tác chạm (không điều khiển được bằng adb trên máy ảo này).

Không có lỗi nào trong mã app xuất hiện trong các lần chạy trên. Không sửa mã sản phẩm.

Không đại diện cho điện thoại thật.


### Thử tích hợp vào dự án mới

Mục đích: làm theo đúng [hướng dẫn tích hợp trong README](../../README.md#tích-hợp-vào-dự-án-khác) trên một app `flutter create` mới, nằm ngoài repo, rồi ghi kết quả thật.

Môi trường: Flutter 3.50.1 (stable). `flutter create --platforms=android` tạo app `host_ocr_app` với `sdk: ^3.14.0`, AGP 9.3.1 (`android/settings.gradle.kts`), Gradle 9.5.0 (`gradle-wrapper.properties`), và `minSdk = flutter.minSdkVersion` (24 theo `FlutterExtension.kt`). Thư mục thử nằm ngoài repo và không được commit.

Làm theo README, trừ bước 3 (model): không chạy setup script, chép file có sẵn trong working tree:

- Sao chép `lib/handwriting_ocr.dart`, toàn bộ `lib/app/` và bốn thư mục `lib/features/{recognition,spelling,live_ocr,translation}/`.
- Thêm tám dependency. Phiên bản đã resolve: `camera` 0.12.2, `flutter_onnxruntime` 1.10.0, `google_mlkit_document_scanner` 0.7.2, `google_mlkit_text_recognition` 1.0.3, `google_mlkit_translation` 1.0.3, `image` 4.13.1, `image_picker` 1.2.4, `unorm_dart` 0.3.4.
- Chép bảy file model vào `assets/models/` của app: `spelling_best_int8.onnx` (0 byte, như trong repo), `word_vocab.json`, `char_vocab.json`, và `assets/models/ocr/` gồm det, encoder, decoder, vocab. Không chạy `tools/setup_ocr_models.py` trong lần thử này, và không tải gì từ mạng.
- Khai báo bảy asset trong `pubspec.yaml`. Thêm `CAMERA` vào `AndroidManifest.xml`. Xóa `test/widget_test.dart` mặc định.
- `lib/main.dart` có hai route: dependency thật (`production()`) và dependency giả. Đoạn mã của README được kiểm tra riêng trong `lib/readme_sample.dart`.

Kết quả lệnh:

- `flutter pub get`: thoát 0.
- `flutter analyze`: 0 lỗi, 9 info (`package:flutter/material.dart` bị đánh dấu deprecated), thoát 1 vì info mặc định là fatal. Sau khi thêm đoạn mã README: 0 lỗi, 10 info.
- `flutter analyze --no-fatal-infos`: thoát 0.
- `flutter build apk --debug --split-per-abi --android-skip-build-dependency-validation`: thoát 0 (`BUILD_EXIT=0`), ra `app-armeabi-v7a-debug.apk`, `app-arm64-v8a-debug.apk` và `app-x86_64-debug.apk`. Trong APK, asset nằm đúng khóa `assets/models/...`. Manifest debug đã gộp `CAMERA`, `RECORD_AUDIO`, `WRITE_EXTERNAL_STORAGE` (từ plugin camera, `maxSdkVersion` 28), `INTERNET`, `ACCESS_NETWORK_STATE`, và `READ_EXTERNAL_STORAGE` (không plugin nào trong pub cache khai báo; nguồn chưa xác định).
- App thử, khi thiếu file `spelling_best_int8.onnx` đã khai báo làm asset: `flutter build bundle --debug` thoát 1 với `No file or variants found for asset: assets/models/spelling_best_int8.onnx`. Build lại sau khi khôi phục file chưa chạy.
- App thử thứ hai dùng `path:` dependency tới repo này, chỉ chạy `flutter build bundle --debug` (thoát 0). Model chỉ có khóa `packages/nhandienchuviettay/assets/...`, không có `assets/models/...`. Vì vậy `path:` dependency không dùng được với code hiện tại. Đây là kết quả build bundle, chưa chạy trên thiết bị.

Lỗi và cách xử lý:

- Test mặc định của `flutter create` gọi `MyApp` và làm `flutter analyze` báo lỗi. Đã thêm bước xóa file này vào README.
- `path:` dependency không chạy được vì khóa asset khác nhau. README đã ghi rõ và không khuyến nghị cách này.

Chưa làm hoặc chưa kiểm chứng:

- Chưa chạy app trên thiết bị hoặc máy ảo. Camera, ML Kit, dịch và ONNX chưa được chạy thật.
- Chưa thử build release, chưa thử build APK không có cờ `--android-skip-build-dependency-validation`.
- Model chính tả trong repo là file 0 byte. Đường đi "không có model AI" chỉ xác định bằng đọc mã, chưa chạy.
- Chưa chạy `tools/setup_ocr_models.py`. Theo đọc mã, script sẽ ghi đè `vietocr_vocab.txt` khi bản checkout là CRLF (933 byte, script mong 701 byte).
