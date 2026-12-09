# OCR-07 · Kết quả đo OCR (đo gốc và các mốc sau)

> **Cảnh báo quan trọng:** bộ đo là `datasets/ocr_eval/synthetic_vi/` (259 ảnh), được **render bằng chữ in (typeset)** từ nhiều font máy tính, không phải chữ viết tay. Trên máy này không có font chữ viết tay nào phủ đủ chữ tiếng Việt (71 font chữ in đạt yêu cầu). Vì vậy mọi con số CER/WER dưới đây là **proxy cơ học**, không phải CER chữ viết tay thật. CER thật phải lấy từ bộ ảnh chụp trên điện thoại của thành viên 1 (OCR-03).

## Điều kiện đo

- Lệnh: `python tools/benchmark_ocr.py --manifest datasets/ocr_eval/synthetic_vi/manifest.json --out-dir out/baseline --tag baseline --warmup 1 --runs 1` (không bật `--with-spelling`).
- Ngày: 09/12/2026. Nhánh `feat/ocr-07-cai-thien-nhan-dien`.
- Đầu ra thô (không commit, nằm trong `out/`, đã được `.gitignore`): `out/baseline/results_baseline.json`, `out/baseline/report_baseline.md`, `out/baseline/run.log`.
- Bộ trọng số dùng cho mọi so sánh trước/sau (phải giữ nguyên khi đo lại):

| File | Kích thước (byte) |
| --- | ---: |
| `assets/models/ocr/ch_PP-OCRv4_det_infer.onnx` (DBNet) | 4 745 517 |
| `assets/models/ocr/vietocr_encoder_fp16.onnx` | 56 840 986 |
| `assets/models/ocr/vietocr_decoder_fp16.onnx` | 20 200 927 |
| `assets/models/ocr/vietocr_vocab.txt` | 933 |
| `assets/models/spelling_best_int8.onnx` | 0 (file giữ chỗ, không dùng được) |

- Khởi tạo phiên (ms): det `341.04`, enc `844.01`, dec `1235.12`.
- Chính tả hậu xử lý: **Chưa chạy (không có spelling_best_int8.onnx thật trên máy này)**. Mọi số "sau chính tả" ở các mốc sau cũng ghi như vậy cho đến khi có file thật.
- Cách tính chữ cái: `char_report` chỉ chuẩn hóa NFC. CER/WER dùng `normalize_vi_text`, có đổi vị trí dấu kiểu cũ sang kiểu mới (ví dụ `òa` thành `oà`). Vì vậy bảng theo ký tự có thể ghi nhận là sai những chữ mà CER/WER coi là đúng (khi đúng từ chỉ khác vị trí dấu). Số theo ký tự do đó hơi bi quan hơn.

## Đo gốc

Kết quả do công cụ in ra (`report_baseline.md`):

- Mẫu OK / lỗi: **259 / 0**
- Micro-CER (OCR thô): **46.63%**
- Macro-CER (OCR thô): **48.36%**
- Micro-WER (OCR thô): **58.17%**
- Tỷ lệ khớp hoàn toàn: **2.3%**
- Thời gian mỗi ảnh (trung bình / trung vị / p95): **2186.0 / 2004.0 / 4352.7 ms**
- Thông lượng: 2112.6 ms/dòng | 30.39 ms/bước giải mã

Thời gian trung bình theo giai đoạn (ms): tiền xử lý `40.2`, DBNet `27.8`, tách hộp `11.8`, VietOCR encoder `399.4`, VietOCR decoder `1703.8`, chính tả `0.0`.

### CER/WER theo điều kiện

| Điều kiện | OK | Lỗi | Micro-CER | Micro-WER | Trung vị (ms) | P95 (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| blur | 37 | 0 | 45.69% | 54.14% | 2408.9 | 3812.8 |
| clear | 37 | 0 | 45.58% | 54.01% | 1658.6 | 2766.4 |
| dim | 37 | 0 | 48.69% | 55.75% | 1672.8 | 3231.0 |
| grid | 37 | 0 | 46.54% | 53.34% | 2104.3 | 2918.7 |
| long_line | 37 | 0 | 54.87% | 64.93% | 2929.3 | 6553.9 |
| tilt_2 | 37 | 0 | 24.20% | 39.97% | 1869.9 | 4010.0 |
| tilt_5 | 37 | 0 | 57.00% | 81.42% | 987.9 | 2940.6 |

### Tỷ lệ lỗi dấu và 20 chữ cái yếu nhất

- `tone_only_error_rate` (trên các chữ có dấu, sai chỉ vì thanh điệu): **3.81%**
- `diacritic_error_rate` (trên các chữ có dấu, sai dấu hoặc thanh): **6.71%**

Các chữ dưới đây được xếp theo recall tăng dần, chỉ tính chữ cái tiếng Việt (`VIETNAMESE_LETTERS`). Dấu cách, dấu câu và ASCII không nằm trong bảng.

| Ký tự | Recall | Đúng / Tổng |
| --- | ---: | ---: |
| `È` | 0.0% | 0 / 24 |
| `Í` | 0.0% | 0 / 24 |
| `Ù` | 0.0% | 0 / 24 |
| `Ĩ` | 0.0% | 0 / 24 |
| `Ắ` | 0.0% | 0 / 24 |
| `Ằ` | 0.0% | 0 / 24 |
| `Ẳ` | 0.0% | 0 / 24 |
| `Ẵ` | 0.0% | 0 / 24 |
| `Ẽ` | 0.0% | 0 / 24 |
| `Ề` | 0.0% | 0 / 24 |
| `Ễ` | 0.0% | 0 / 24 |
| `ễ` | 0.0% | 0 / 24 |
| `ỉ` | 0.0% | 0 / 24 |
| `Ỡ` | 0.0% | 0 / 24 |
| `ỡ` | 0.0% | 0 / 24 |
| `Ỳ` | 0.0% | 0 / 24 |
| `Ỵ` | 0.0% | 0 / 24 |
| `ỵ` | 0.0% | 0 / 24 |
| `Ã` | 4.2% | 1 / 24 |
| `ĩ` | 4.2% | 1 / 24 |

Cả 20 chữ này đều có 24 lần xuất hiện trong nhãn của bộ đo. Chưa kiểm tra xem chúng nằm ở ảnh liệt kê hay ở câu văn.

### Top nhầm lẫn (chữ đúng → chữ dự đoán)

| Đúng | Dự đoán | Số lần |
| --- | --- | ---: |
| `n` | (xóa) | 639 |
| `h` | (xóa) | 380 |
| `g` | (xóa) | 374 |
| `t` | (xóa) | 293 |
| `c` | (xóa) | 270 |
| `i` | (xóa) | 243 |
| `a` | (xóa) | 167 |
| `à` | (xóa) | 156 |
| `v` | (xóa) | 141 |
| `đ` | (xóa) | 119 |

Tất cả 10 nhầm lẫn hàng đầu đều là **xóa** (chữ đúng bị bỏ sót), không phải thay thế bằng chữ khác. Đây là dấu hiệu quan trọng nhất của đợt đo này.

### Mẫu tệ nhất (theo CER thô, công cụ in ra)

- `clear_036`: CER 393.10%, nhãn là danh sách chữ hoa `Í Ĩ Ó Ò ...`, OCR đọc thành chuỗi lặp `nghĩ nghĩ ...`.
- `grid_031`: CER 223.40%, cũng là danh sách chữ hoa.
- `blur_034`: CER 223.40%, danh sách chữ hoa.
- `dim_031`: CER 221.28%, danh sách chữ hoa.
- `dim_034`: CER 221.28%, danh sách chữ hoa.

CER trên 100% là do OCR chèn nhiều chữ hơn nhãn (CER có thể vượt 100%).

## Phân tích thêm (tính lại từ `results_baseline.json`, không phải đầu ra của công cụ)

Phần này do tôi tính lại bằng một đoạn script đọc `out/baseline/results_baseline.json`, không phải số công cụ in ra. Dùng để kiểm tra kết luận, không thay thế bảng ở trên.

- Có 58 / 259 mẫu là ảnh liệt kê chữ hoa (trung bình 50 ký tự nhãn). Phần còn lại là câu văn (trung bình 91 ký tự).
- Micro-CER theo điều kiện, tách hai loại mẫu:

| Điều kiện | Liệt kê chữ hoa (9 mẫu) | Câu văn (28 mẫu) |
| --- | ---: | ---: |
| blur | 60.2% | 43.2% |
| clear | 63.6% | 42.4% |
| dim | 76.2% | 43.9% |
| grid | 60.5% | 44.1% |
| long_line | 64.7% (4 mẫu) | 53.8% (33 mẫu) |
| tilt_2 | 41.9% | 21.1% |
| tilt_5 | 56.7% | 57.1% |

- Khớp hoàn toàn: chỉ `tilt_2` có 6 mẫu; các điều kiện khác có 0.
- Hệ quả: các điều kiện không kiểm soát được văn bản. `tilt_2` câu văn (21.1%) thấp hơn `clear` câu văn (42.4%), nên **không thể tách hiệu ứng nghiêng khỏi nội dung câu** trong bộ này.

## Xếp hạng điểm yếu và thứ tự Task 4-6

Kết luận (mặc định): **nghiêng → cắt dòng dài → beam search**.

1. **Số liệu ủng hộ giữ hai mục đầu.** `tilt_5` (57.00%) và `long_line` (54.87%) là hai điều kiện có CER cao nhất trong bảng chính, trong khi `tilt_2` chỉ 24.20%. Trên câu văn, `tilt_5` (57.1%) và `long_line` (53.8%) cũng là hai mức cao nhất, đây là số tôi tính lại.
2. **Số liệu không đủ để chốt thứ tự giữa nghiêng và dòng dài.** Hai điều kiện gần ngang nhau khi chỉ xét câu văn, và phép so sánh bị ảnh hưởng bởi nội dung khác nhau giữa các điều kiện (xem phần phân tích thêm).
3. **Lỗi chủ yếu là mất chữ (xóa), không phải nhận sai chữ.** Top nhầm lẫn toàn là `(xóa)`. Điều này phù hợp với giả thuyết dòng dài bị cắt hoặc giải mã dừng sớm, nên đáng cân nhắc đưa Task 5 (cắt dòng dài) lên trước Task 4 (nghiêng). Đây là quyết định cần nhóm xác nhận, chưa phải kết luận chắc chắn.
4. **Beam search (Task 6) chưa có bằng chứng.** Số liệu chưa cho thấy lỗi do chọn sai chuỗi trong các phương án cạnh tranh. Nên đo lại sau Task 4-5 trước khi quyết định.
5. **Điểm chung:** ngay cả câu văn ở điều kiện `clear` (42.4%) cũng đã cao. Nghiêng và dòng dài không giải thích được toàn bộ sai số. Cần cẩn thận khi kết luận trên bộ chữ in này.

Đề xuất: giữ thứ tự mặc định cho đến khi nhóm xem xét mục 3. Nếu nhóm đồng ý, đổi Task 4 và Task 5 cho nhau.

## Chống nghiêng

Chưa chạy (đây là mốc của Task 4, sẽ ghi sau khi có thay đổi).

## Cắt dòng dài

Chưa chạy (đây là mốc của Task 5, sẽ ghi sau khi có thay đổi).

## Beam search

Chưa chạy (đây là mốc của Task 6, sẽ ghi sau khi có thay đổi).

## Giao diện decoder

Chưa chạy (sẽ ghi khi có thay đổi giao diện decoder).
