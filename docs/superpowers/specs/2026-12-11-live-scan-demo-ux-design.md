# Thiết kế nâng cấp màn hình Quét trực tiếp cho Demo (`OCR-09`)

## Mục đích & Lý do
- Trước đây `LiveScanPage` tự quét ngay khi phát hiện 3 khung hình ít biến động (~0,5 giây), nên khi camera mới mở còn mờ hoặc người dùng chưa kịp canh khung, máy đã chụp và nhận diện sai.
- Khi trình bày (demo) cho giảng viên xem, màn hình cần giữ nguyên kết quả đầu tiên đủ nổi bật và dễ đọc, đồng thời có nút chủ động quét lại ngay nếu kết quả chưa như ý.

## Mục tiêu
1. Mở màn hình ở trạng thái canh khung (chưa tự quét), hỗ trợ chạm vào vùng xem trước camera để lấy nét tay, chỉ bắt đầu quét khi người dùng bấm **Bắt đầu quét**.
2. Sau khi bấm **Bắt đầu quét**, đợi khung hình ổn định ngắn (~0,5 giây) để hết rung tay do thao tác chạm rồi mới chụp và OCR; khi có kết quả đầu tiên thì **dừng hẳn việc tự quét**.
3. Hiển thị kết quả nhận diện nổi bật ở trung tâm màn hình (**Phương án 1**) kèm 2 nút rõ ràng ở đáy: **Quét lại** và **Dùng văn bản này**.

## Ngoài phạm vi
- Không thay đổi pipeline OCR (`DBNet + VietOCR`), không thay đổi luồng chụp tài liệu ML Kit hay màn hình chỉnh sửa chính tả chính.
- Không sửa các kiểu/giao diện công khai xuất qua `lib/handwriting_ocr.dart`.

## Điều cần tránh (Anti-goals)
- Không tự động quét đè mất kết quả khi người dùng nhấc hoặc xoay điện thoại đưa cho giảng viên xem.
- Không chụp ngay tại thời điểm ngón tay vừa chạm nút làm rung mờ ảnh.
- Không lặp quét vô hạn khi ảnh không có chữ hoặc lần nhận diện bị lỗi.

## Ràng buộc kỹ thuật
- Giữ nguyên hợp đồng công khai trong `lib/handwriting_ocr.dart` (`LiveCameraSource`, `LumaFrame`, `HandwritingOcrPage`, `HandwritingOcrDependencies`, ...).
- Giữ `lib/features/live_ocr/domain/live_camera_source.dart` thuần Dart (không import Flutter/UI).
- Không thêm thư viện pub mới; giữ nguyên hàng đợi `SerializedPhotoTextRecognizer`, vòng đời `paused/resumed/inactive`, màn hình lỗi quyền/không có camera và công tắc **Dịch sang tiếng Anh** khi `translator != null`.
- Đạt `dart format`, `flutter analyze` và `flutter test`.

## Các phương án đã cân nhắc
1. **Phương án 1 — Thẻ kết quả nổi bật ở trung tâm *(Đã chọn)*:** Phủ lớp nền tối nhẹ lên camera, hiển thị thẻ kết quả sáng tương phản cao ngay giữa màn hình (~55–65% chiều cao), chữ cỡ lớn (`23sp`, giãn dòng `1.5`), công tắc dịch gọn trong thẻ và 2 nút **Quét lại** / **Dùng văn bản này** ghim dưới đáy. Được chọn vì chữ to, rõ và sạch nhất khi đứng demo, không bị cảnh camera phía sau gây rối mắt.
2. **Phương án 2 — Chia đôi đối chiếu (35% ảnh vừa chụp / 65% kết quả):** Hiển thị lại ảnh vừa chụp ở phía trên để đối chiếu trực tiếp, nhưng vùng hiển thị chữ bị thu hẹp hơn Phương án 1.
3. **Phương án 3 — Hộp kết quả ghim nửa trên + camera trực tiếp bên dưới:** Camera vẫn chạy ở nửa dưới gây phân tán khi xoay máy và tách xa vùng kết quả khỏi cụm nút bấm ở đáy.

## Luồng hoạt động & Giao diện đã chốt
1. **Canh khung (`ready`):** Camera xem trước toàn màn hình; chạm lên vùng xem trước để lấy nét tay (kèm vòng tròn phản hồi ngắn); thanh hướng dẫn gọn ở trên và nút **Bắt đầu quét** ở đáy.
2. **Đang quét (`waitingForStillCamera` → `reading`):** Sau khi bấm **Bắt đầu quét**, đặt lại bộ đếm ổn định để chờ ~0,5 giây đứng yên rồi mới chụp và gọi OCR.
3. **Có kết quả (`showing`):** Dừng tự quét. Hiển thị nền tối mờ + thẻ kết quả sáng ở trung tâm màn hình (cỡ chữ lớn, cuộn được nếu văn bản dài), kèm công tắc **Dịch sang tiếng Anh** (nếu có `translator`) và 2 nút ở đáy: **Quét lại** và **Dùng văn bản này**.
4. **Không có chữ (`noText`) / Lỗi đọc (`error`):** Dừng tự quét, hiển thị thông báo ngắn gọn ở giữa màn hình và nút **Quét lại**.
5. **Quét lại:** Xóa kết quả/lỗi cũ và quay về trạng thái canh khung (`ready`), sẵn sàng cho lần bấm **Bắt đầu quét** tiếp theo.
6. **Dùng văn bản này:** Trả văn bản về `HandwritingOcrPage` và giải phóng camera như hiện tại.
