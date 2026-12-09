# OCR-07 · Kết quả đo OCR (đo gốc và các mốc sau)

> **Cảnh báo quan trọng:** bộ đo là `datasets/ocr_eval/synthetic_vi/` (165 ảnh, 3 nhóm), được **render bằng chữ in (typeset)** từ font máy tính, không phải chữ viết tay. Không có font chữ viết tay nào trên máy này phủ đủ chữ tiếng Việt. Lệnh đếm: 71 trong 336 file font trong `C:\Windows\Fonts` phủ đủ chữ (xem mục Điều kiện đo). Vì vậy mọi con số CER/WER là **proxy cơ học**, không phải CER chữ viết tay thật. CER thật phải lấy từ ảnh chụp của thành viên 1 (OCR-03).

## Điều kiện đo

- Bộ ảnh: `python tools/make_vi_coverage_set.py --font-dir C:\Windows\Fonts --seed 7` (165 mục trong `manifest.json`):
  - nhóm `paired`: 24 câu (`PAIRED_SENTENCES`, mỗi câu ≤ 60 ký tự) × 6 điều kiện `clear`, `tilt_2`, `tilt_5`, `dim`, `grid`, `blur` (144 mục). Font chọn theo chỉ số câu, nên 6 ảnh của cùng một câu chỉ khác nhau ở điều kiện;
  - nhóm `long_line`: 8 dòng, mỗi dòng nối 2-3 câu trong cùng 24 câu, ≥ 90 ký tự (8 mục);
  - nhóm `letters`: 13 dòng luyện dấu phủ các chữ còn thiếu (13 mục).
- Font: `split_fonts_by_coverage` trên 336 file `.ttf`/`.otf` của `C:\Windows\Fonts` cho **71 font** đạt yêu cầu phủ chữ tiếng Việt và 265 font bị bỏ qua. Bộ ảnh dùng **24 font** (`writer`, đếm bằng script trên manifest): nhóm `paired` 24, `long_line` 8 và `letters` 13 (đều nằm trong 24 font đầu). Lệnh đếm: `PYTHONPATH=tools python -c "import make_vi_coverage_set as m; ..."`.
- Benchmark: `python tools/benchmark_ocr.py --manifest datasets/ocr_eval/synthetic_vi/manifest.json --out-dir out/baseline-paired --tag baseline-paired --warmup 1 --runs 1 --save-overlays` (không `--with-spelling`). Đầu ra thô (không commit, nằm trong `out/`, đã được `.gitignore`): `out/baseline-paired-run.log`, `out/baseline-paired/results_baseline-paired.json`, `out/baseline-paired/report_baseline-paired.md`, `out/baseline-paired/overlays/`.
- Bảng theo nhóm và chữ cái: `python tools/diagnose_ocr_samples.py --results out/baseline-paired/results_baseline-paired.json --manifest datasets/ocr_eval/synthetic_vi/manifest.json --summary`.
- Chẩn đoán: `python tools/diagnose_ocr_samples.py ... --condition clear --worst 10 --traced 3` và `... --condition long_line --worst 8 --traced 3` (chỉ đọc, không đổi code pipeline).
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
- Cách tính chữ cái: `char_report` chỉ chuẩn hóa NFC. CER/WER dùng `normalize_vi_text`, có đổi vị trí dấu kiểu cũ sang kiểu mới (ví dụ `òa` thành `oà`). Vì vậy bảng theo ký tự có thể ghi nhận là sai những chữ mà CER/WER coi là đúng.

## Đo gốc (bị thay thế: điều kiện lẫn nội dung)

Lần đo đầu trên bộ 259 ảnh cũ (`out/baseline`) **bị thay thế**, vì bộ đó có ba lỗi thiết kế: cùng một chỉ số đổi font giữa các điều kiện (0/37 chỉ số dùng chung font), `long_line` có nội dung khác với các điều kiện còn lại (20/37 chỉ số), và nhóm chữ hoa luyện dấu bị trộn vào các điều kiện thường. Các số dưới đây chỉ giữ để tham chiếu, **không dùng để so sánh điều kiện**:

- Micro-CER 46.63%, Macro-CER 48.36%, Micro-WER 58.17%, khớp hoàn toàn 2.3% (259 mẫu).
- Micro-CER theo điều kiện cũ: blur 45.69%, clear 45.58%, dim 48.69%, grid 46.54%, long_line 54.87%, tilt_2 24.20%, tilt_5 57.00%.
- 10 nhầm lẫn hàng đầu đều là xóa chữ (ví dụ `n` → xóa 639 lần), nhưng phần lớn các lỗi này nằm trong ảnh chữ hoa, nên không phản ánh riêng dòng chữ thường.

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

Lưu ý: mỗi điều kiện chỉ có 24 mẫu, nên chênh lệch dưới khoảng 2 điểm % CER chưa đủ chắc chắn. Ví dụ `tilt_2` (0.18%) thấp hơn `clear` (1.64%) là nhiễu của mẫu nhỏ, không phải bằng chứng rằng nghiêng nhẹ giúp nhận dạng.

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

### 10 mẫu `clear` tệ nhất

Chỉ 5 mẫu `clear` có lỗi (khớp hoàn toàn 19/24); 5 mẫu còn lại trong bảng là khớp hoàn toàn, được thêm để đủ 10 dòng.

| ID | CER | Nhãn | Dự đoán | Phân loại |
| --- | ---: | --- | --- | --- |
| `clear_006` | 13.3% | Mẹ dặn con ăn đủ rau xanh và đi ngủ đúng giờ. | Mẹ dặn con ăn đủ rau xanh và đi ngủ đúng giủ đúng | thay chữ cuối câu, chèn |
| `clear_008` | 10.2% | Cuối tuần, cả nhà đạp xe ra bờ hồ ngắm hoàng hôn. | Cuối tuần, cả nhà đạp xe ra bờ hồ ngắm hoàn. | thay từ (xóa một phần từ) |
| `clear_023` | 6.2% | Chú bé ham học, tối nào cũng đọc sách đến khuya. | Chú bé ham học, tối nào cũng đọc sách đến khu | **xóa phần cuối** |
| `clear_011` | 6.1% | Cô giáo khen những bài viết cẩn thận và sạch đẹp. | Cô giáo khen những bài viết cẩn thận và sạch đ đ | thay từ |
| `clear_019` | 2.3% | Mặt bàn gỗ nhẵn bóng được lau bằng khăn ẩm. | Mặt bàn gỗ nhắn bóng được lau bằng khăn ẩm. | sai dấu (`ẵ` → `ắ`) |

Phân loại: 1 xóa phần cuối, 3 thay từ, 1 sai dấu. Không có ca nào xóa cả dòng. Nhãn "missing diacritics" của script nghĩa là đúng chữ nhưng sai dấu thanh hoặc mũ, không phải là thiếu dấu.

### Vết theo dõi pipeline (3 mẫu `clear` tệ nhất có lỗi)

| Mẫu | Số hộp | Hộp (W × H) | targetW (chưa kẹp → kẹp 1024) | Hệ số nén | Số token giải mã | Số bước | Dừng do |
| --- | ---: | --- | --- | ---: | ---: | ---: | --- |
| `clear_006` | 1 | 1180 × 66 | 572.1 → 572 | 1.00 | 50 | 50 | `<eos>` |
| `clear_008` | 1 | 1169 × 61 | 613.2 → 613 | 1.00 | 45 | 45 | `<eos>` |
| `clear_023` | 1 | 941 × 53 | 568.2 → 568 | 1.00 | 46 | 46 | `<eos>` |

- Ảnh work: 1280 × 120, 1280 × 122, 1053 × 112. Khung mực (ink) của `clear_023` nằm trong khoảng x 25-931, hộp x 10-951: hộp bao trọn dòng, không bị cắt.
- Overlay (`out/baseline-paired/overlays/`): cả ba ảnh đều có một khung xanh bao trọn dòng. Với `clear_023`, chữ "khuya." nằm trong khung nhưng dự đoán dừng ở "khu". Với `clear_006`, khung bao trọn và lỗi là thay chữ cuối ("giờ" → "giủ đúng"), không phải cắt.

### Vết theo dõi `long_line` (3 mẫu tệ nhất)

| Mẫu | CER | Số hộp | Hộp (W × H) | targetW (chưa kẹp → kẹp) | Hệ số nén | Số token | Dừng do | Phần bị mất |
| --- | ---: | ---: | --- | --- | ---: | ---: | --- | --- |
| `long_line_003` | 56.2% | 1 | 1177 × 37 | 1017.9 → 1018 | 1.00 | 54 | `<eos>` | câu thứ 2 hoàn toàn |
| `long_line_006` | 50.4% | 1 | 1155 × 35 | 1056.0 → 1024 | 1.03 | 70 | `<eos>` | câu thứ 2 và 3 |
| `long_line_004` | 49.3% | 1 | 1183 × 32 | 1183.0 → 1024 | 1.16 | 70 | `<eos>` | cắt giữa câu ở "một c" |

Cả 8 mẫu `long_line` đều có lỗi xóa phần cuối (theo phân loại). Trong 3 mẫu được theo dõi, mỗi dòng là một hộp duy nhất bao trọn mực; decoder dừng bằng `<eos>` sau 54-70 token, còn giới hạn là 128 bước.

### Giả thuyết và bằng chứng

- **(a) Hộp dòng bị cắt hoặc thiếu:** bị loại trên các mẫu được theo dõi. Mỗi dòng có đúng một hộp, và hộp bao trọn khung mực (`long_line_003`: hộp 0-1177, mực 15-1164).
- **(b) Decoder dừng sớm (`<eos>`):** **giả thuyết chính.** Ở cả 6 mẫu được theo dõi (3 clear có lỗi + 3 long_line), decoder phát `<eos>` trước khi hết dòng, chưa đạt giới hạn 128 bước. Mẫu `clear_023` và `long_line_003` là bằng chứng rõ nhất: nội dung còn lại có trong khung nhưng không được giải mã. Ba mẫu `long_line` được theo dõi dừng ở 54-70 token, trong khi ba mẫu clear được theo dõi (≈ 45-50 token) cũng dừng ở mức tương tự; số mẫu còn nhỏ nên chưa kết luận được ngưỡng độ dài. Nguyên nhân cụ thể trong mô hình chưa được xác định; đây là giả thuyết có hướng, chưa phải kết luận nhân quả.
- **(c) Kẹp targetW ở 1024:** **ảnh hưởng nhỏ.** Chỉ 2/3 mẫu long_line được theo dõi bị kẹp (hệ số nén 1.03 và 1.16). Mẫu `long_line_003` không bị kẹp (1018) vẫn mất câu thứ 2, nên kẹp không giải thích được việc mất nội dung.
- **Lỗi thay chữ trên mẫu clear:** là lỗi của decoder (chọn sai ký tự, ví dụ `hoàng` → `hoàn`, `giờ` → `giủ đúng`), không phải lỗi phát hiện. Đây là lỗi mà beam search có thể giảm, nhưng bằng chứng hiện có chỉ là 3/5 ca lỗi clear.
- Giới hạn: chỉ theo dõi 3 mẫu mỗi nhóm (đúng yêu cầu tối thiểu). Chưa đếm số hộp cho toàn bộ 144 mẫu paired, nên chưa khẳng định "mọi dòng đều một hộp" cho toàn bộ bộ dữ liệu.

## Xếp hạng điểm yếu và thứ tự Task 4-6

Kết luận cập nhật: điểm yếu lớn nhất là **dòng dài (`long_line`, 47.54%)**, cao hơn nhóm paired (1.89%) khoảng 25 lần. Nguyên nhân có hướng là decoder dừng sớm ở khoảng 50-70 token, không phải cắt hộp.

- Nhóm paired: điểm yếu chính là `tilt_5` (Micro-CER 3.38%, Micro-WER 13.85%, so với `clear` 1.64% và 3.08%). `blur` 3.19% là điểm yếu thứ hai. `tilt_2` không tệ hơn `clear`, nên không có bằng chứng rằng nghiêng nhẹ là vấn đề.
- Nhóm `letters` (83.80%) gồm dòng luyện dấu chữ hoa, có ít mẫu (13 dòng) và là một loại đầu vào khác; không dùng nhóm này để xếp Task 4-6 khi chưa có chữ viết tay thật.
- Ngoài ra: tỷ lệ lỗi dấu thấp (1.71%), nên lỗi chủ yếu là xóa và thay chữ, không phải thiếu dấu.

Thứ tự đề xuất:
1. **Task 5 (cắt dòng dài) trước:** nhắm trực tiếp vào khoảng cách lớn nhất (47.54% so với 1.89%) và vào hiện tượng dừng sớm trên dòng dài. Cần kiểm tra lại sau khi cắt xem `<eos>` sớm có biến mất không.
2. **Task 4 (chống nghiêng) sau:** cải thiện có thể đo được cho `tilt_5` (3.38% → mục tiêu gần 1.64%), nhưng chênh lệch nhỏ hơn nhiều so với Task 5.
3. **Task 6 (beam search) cuối:** có thể giảm lỗi thay chữ trên dòng ngắn, nhưng chưa có bằng chứng rằng nó sửa được `<eos>` sớm (chọn token `<eos>` vẫn là lựa chọn tốt nhất ở mỗi bước). Làm sau khi đã có số đo của Task 5.

Các sửa đổi so với bản trước: (1) số "43 font" và "71 font chữ in đạt yêu cầu" trong bản cũ không có lệnh đếm đi kèm; bản này ghi 71 font đạt yêu cầu (lệnh đếm ở trên) và 24 font được bộ ảnh dùng (đếm từ manifest). (2) Ghi chú cũ "`long_line` có nội dung khác ở 20/37 chỉ số" là đúng với bộ cũ, nhưng bộ mới đã sửa: `long_line` là các câu paired nối lại.

## Chống nghiêng

Chưa chạy (đây là mốc của Task 4, sẽ ghi sau khi có thay đổi).

## Cắt dòng dài

Chưa chạy (đây là mốc của Task 5, sẽ ghi sau khi có thay đổi).

## Beam search

Chưa chạy (đây là mốc của Task 6, sẽ ghi sau khi có thay đổi).

## Giao diện decoder

Chưa chạy (sẽ ghi khi có thay đổi giao diện decoder).
