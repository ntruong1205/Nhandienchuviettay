# Bảng công việc

Trạng thái dùng chung gồm `Chờ`, `Đang làm`, `Chờ review` và `Xong`.

| Mã | Phụ trách | Công việc | Phụ thuộc | Trạng thái | PR hoặc bàn giao |
| --- | --- | --- | --- | --- | --- |
| OCR-01 | Codex | Chuyển đồ án sang OCR camera và tích hợp bản thử nghiệm sửa chính tả tiếng Việt | | Chờ review | [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung) |
| OCR-02 | Thành viên 1 | Kiểm tra camera và ML Kit trên ảnh chữ viết tay từ thiết bị Android thật | OCR-01 | Chờ | Dự kiến trộn với `feat/ocr-02-kiem-chung-android-that` (dòng này và HANDOVER): giữ cả hai khi merge. |
| OCR-03 | Thành viên 1 | Lập bộ ảnh có đáp án và đo CER cho nhiều điều kiện chụp | OCR-02 | Chờ | |
| OCR-04 | Codex | Nâng cấp OCR chữ viết tay offline (khử lưới ô ly + DBNet + VietOCR ONNX) và sửa lỗi treo "Đang kiểm tra" của ONNX chính tả | OCR-01, SP-04 | Chờ review | [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung) |
| OCR-05 | Codex | Bộ benchmark đo tốc độ & độ chính xác (CER/WER) cho pipeline DBNet + VietOCR ONNX và telemetry trên Android | OCR-04 | Chờ review | [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung) |
| OCR-06 | Codex | Tích hợp model VietOCR fine-tune `vietocr_htr_v2` ONNX FP16 vào app Flutter, lọc token `<mask>=3` và cấu hình ProGuard release | OCR-04, OCR-05 | Chờ review | [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung) |
| OCR-07 | Codex | Cải thiện nhận diện chữ viết tay: cắt dòng dài (bật mặc định), chống nghiêng và beam search (không qua cổng, đang tắt), bộ đo theo ký tự. Chưa kiểm chứng trên điện thoại thật | OCR-06 | Chờ review | [Kế hoạch](../docs/superpowers/plans/2026-12-09-cai-thien-nhan-dien-chu-viet-tay.md), [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung), [Hướng dẫn đo máy thật](../docs/ocr-improvement/ban-giao-test-may-that.md) |
| OCR-08 | Codex | Camera quét trực tiếp, nút chọn chế độ, dịch trên máy và hướng dẫn tích hợp trong README. Chưa kiểm chứng trên điện thoại thật | OCR-07 | Chờ review | [Kế hoạch](../docs/superpowers/plans/2026-12-09-camera-truc-tiep-va-tich-hop.md), [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung), [Hướng dẫn đo máy thật](../docs/ocr-improvement/ban-giao-test-may-that.md) |
| OCR-09 | Antigravity | Nâng cấp UX màn quét trực tiếp cho demo: nút Bắt đầu quét, chạm lấy nét, dừng tự quét sau kết quả đầu tiên, thẻ kết quả nổi bật trung tâm và nút Quét lại | OCR-08 | Chờ review | [Thiết kế](../docs/superpowers/specs/2026-12-11-live-scan-demo-ux-design.md), [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung) |
| SP-01 | Thành viên 2 | Mở rộng gợi ý theo ngữ cảnh câu và bộ ca kiểm thử tiếng Việt | OCR-01 | Chờ | |
| SP-02 | Thành viên 2 | Kiểm thử duyệt gợi ý, sửa tay và đo tỷ lệ gợi ý sai trên câu đúng | SP-01 | Chờ | |
| SP-03 | Codex | Đánh giá khả năng tích hợp Vietnamese Spell Correction | | Xong | [Kết quả đánh giá](handoffs/HANDOVER.md#công-việc-chung) |
| SP-04 | Codex | Tích hợp backend AI offline ONNX (`best_327000`), ML Kit Document Scanner và kiểm tra chính tả realtime | OCR-01, SP-03 | Chờ review | [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung) |
| SP-05 | Codex | Hoàn thiện giao diện Material 3 tối ưu dấu tiếng Việt, gạch chân lượn sóng đỏ và thanh gợi ý realtime | SP-04 | Chờ review | [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung) |
| QA-01 | Thành viên 1 | Thử luồng OCR từ camera, đóng gói APK và kiểm tra thiết bị demo | OCR-03, SP-02 | Chờ | |
| QA-02 | Thành viên 2 | Tổng hợp CER trước và sau khi duyệt chính tả, chuẩn bị kịch bản demo | OCR-03, SP-02 | Chờ | |
| COORD-01 | Codex | Tạo nhật ký bàn giao và hướng dẫn agent cập nhật | | Chờ review | [Bàn giao chung](handoffs/HANDOVER.md) |
| DOC-01 | Antigravity | Soạn lại README hướng dẫn tích hợp từng bước và bộ tài liệu kiến trúc/công nghệ | | Xong | [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung) |
| DOC-02 | Antigravity | Soạn tài liệu thuyết trình dự án (MVP & công nghệ, 2 phiên bản học thuật và phổ thông trong 1 file) | DOC-01 | Xong | [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung) |
| DOC-03 | Antigravity | Soạn tài liệu lưu ý khi thuyết trình Mobile (dùng từ chuyên ngành vừa đủ, ánh xạ bằng chứng, demo 6 bước & phản biện) | DOC-02 | Xong | [Bàn giao chung](handoffs/HANDOVER.md#công-việc-chung) |
