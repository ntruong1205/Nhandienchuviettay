# OCR-07 · Kết quả đo OCR (đo gốc và các mốc sau)

> **Cảnh báo quan trọng:** bộ đo là `datasets/ocr_eval/synthetic_vi/` (259 ảnh), được **render bằng chữ in (typeset)** từ nhiều font máy tính, không phải chữ viết tay. Trên máy này không có font chữ viết tay nào phủ đủ chữ tiếng Việt (71 font chữ in đạt yêu cầu phủ chữ cái; bộ ảnh dùng 43 font, đếm từ trường `writer` của manifest). Vì vậy mọi con số CER/WER dưới đây là **proxy cơ học**, không phải CER chữ viết tay thật. CER thật phải lấy từ bộ ảnh chụp trên điện thoại của thành viên 1 (OCR-03).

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

Các chữ dưới đây được xếp theo recall tăng dần, chỉ tính chữ cái tiếng Việt (`VIETNAMESE_LETTERS`). Dấu cách, dấu câu và ASCII không nằm trong bảng. Báo cáo theo ký tự chỉ tính **thay thế** và **xóa**; **chèn** không được tính vì không có ký tự nhãn để gắn với nó, nên số liệu theo ký tự không phản ánh phần lỗi chèn.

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

**Cảnh báo:** cả 20 chữ này đều có đúng 24 lần xuất hiện trong nhãn, tổng 480 lần. Kiểm tra trên manifest: 464/480 lần là token một ký tự, 16/480 lần nằm trong từ dài hơn. Token một ký tự có khả năng nằm trong ảnh bảng chữ (chưa kiểm tra riêng từng ảnh), nên bảng này có thể do ảnh bảng chữ chi phối, không phản ánh riêng từng chữ. **Không dùng 20 chữ yếu nhất này để xếp thứ tự Task 4-6.**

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

Trong số chữ cái tiếng Việt, cả 10 nhầm lẫn hàng đầu đều là **xóa** (chữ đúng bị bỏ sót), không phải thay thế bằng chữ khác. Đây là dấu hiệu quan trọng nhất của đợt đo này.

### Mẫu tệ nhất (theo CER thô, công cụ in ra)

- `clear_036`: CER 393.10%, nhãn là danh sách chữ hoa `Í Ĩ Ó Ò ...`, OCR đọc thành chuỗi lặp `nghĩ nghĩ ...`.
- `grid_031`: CER 223.40%, cũng là danh sách chữ hoa.
- `blur_034`: CER 223.40%, danh sách chữ hoa.
- `dim_031`: CER 221.28%, danh sách chữ hoa.
- `dim_034`: CER 221.28%, danh sách chữ hoa.

CER trên 100% là do OCR chèn nhiều chữ hơn nhãn (CER có thể vượt 100%).

## Xếp hạng điểm yếu và thứ tự Task 4-6

Thứ tự Task 4-6 **chưa được quyết định bằng bảng đo gốc này**. Quyết định sẽ được đưa ra sau chẩn đoán Task 3b (bộ ghép cặp, do controller thực hiện để đo lại).

- Bảng chính chỉ cho thấy `tilt_5` (57.00%) và `long_line` (54.87%) có Micro-CER cao nhất, còn `tilt_2` thấp (24.20%).
- Nội dung văn bản: sáu điều kiện `blur`, `clear`, `dim`, `grid`, `tilt_2`, `tilt_5` dùng cùng một câu cho cùng một chỉ số mẫu (kiểm tra trên manifest: 37/37 chỉ số). `long_line` có nội dung khác ở 20/37 chỉ số, ghép ảnh bảng chữ với câu. Vì vậy so sánh `long_line` với các điều kiện còn lại bị lẫn nội dung.
- Biến gây nhiễu chính khi so `clear` với `tilt_*` là **font (writer)**. Font đổi theo từng điều kiện cho cùng một câu (ví dụ chỉ số 18: `clear` = `calibrib`, `tilt_2` = `calibrii`). Không chỉ số nào dùng cùng một font ở mọi điều kiện (0/37). Trên cùng câu, `tilt_2` 24.20% so với `clear` 45.58% (báo cáo §4) có thể do hỗn hợp font khác nhau, nên chưa quy được chênh lệch này cho nghiêng.
- Lỗi chủ yếu trong top nhầm lẫn là xóa chữ (trong số chữ cái tiếng Việt). Điều này gợi ý dòng dài bị cắt hoặc giải mã dừng sớm, nhưng chưa được chẩn đoán.
- Beam search: bảng này chưa có bằng chứng nào về lỗi chọn sai chuỗi.
- Không dùng bảng 20 chữ cái yếu nhất để xếp thứ tự (xem cảnh báo ở trên).

## Chống nghiêng

Chưa chạy (đây là mốc của Task 4, sẽ ghi sau khi có thay đổi).

## Cắt dòng dài

Chưa chạy (đây là mốc của Task 5, sẽ ghi sau khi có thay đổi).

## Beam search

Chưa chạy (đây là mốc của Task 6, sẽ ghi sau khi có thay đổi).

## Giao diện decoder

Chưa chạy (sẽ ghi khi có thay đổi giao diện decoder).
