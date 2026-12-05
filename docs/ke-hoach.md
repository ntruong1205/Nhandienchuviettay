# Kế hoạch đồ án cho hai thành viên

**Mục tiêu demo** — Dùng camera Android chụp câu tiếng Việt viết tay trên giấy, chuyển ảnh thành văn bản, duyệt gợi ý sửa chính tả theo ngữ cảnh trong câu, sửa tay và sao chép kết quả.

Nhóm phát triển giao diện và logic tính năng bằng Dart với Flutter. Camera và OCR dùng plugin Flutter chạy trên thiết bị. Kế hoạch dự kiến bốn tuần và lấy bản thử nghiệm làm điểm bắt đầu.

| Tuần | Thành viên 1 · Camera và OCR | Thành viên 2 · Chính tả tiếng Việt | Kết quả chung |
| --- | --- | --- | --- |
| 1 | Thử luồng chụp ảnh và nhận diện trên Android thật. Chuẩn bị bộ ảnh chữ viết tay có bản chép đáp án. | Rà quy tắc cụm từ hiện có. Chuẩn bị câu lỗi dấu, sai chính tả theo ngữ cảnh, câu đúng và tên riêng. | Có bộ dữ liệu mẫu để hai phần kiểm tra độc lập. |
| 2 | Đo lỗi OCR với ảnh rõ, thiếu sáng, nghiêng và nhiều kiểu chữ. Cải thiện hướng dẫn chụp dựa trên lỗi đã gặp. | Mở rộng gợi ý bằng ngữ cảnh lân cận. Kiểm tra cách giữ dấu câu, khoảng trắng và kiểu viết hoa. | Báo cáo các lỗi thường gặp và kết quả kiểm thử từng phần. |
| 3 | Rà toàn bộ luồng chụp, hủy chụp, ảnh không có chữ, chụp lại và đối chiếu văn bản OCR gốc. | Rà luồng duyệt gợi ý, sửa tay và kiểm tra lại. Đo tỷ lệ gợi ý đúng và gợi ý sai. | Chạy thử end-to-end trên Android với dữ liệu cả hai thành viên. |
| 4 | Đóng gói APK, kiểm tra thiết bị demo và chuẩn bị ảnh viết tay. | Tổng hợp kết quả OCR trước và sau khi duyệt chính tả. Viết báo cáo và kịch bản trình bày. | Có APK demo, số liệu đo và giới hạn đã quan sát. |

## Tiêu chí nghiệm thu

- Người dùng mở camera, chụp chữ viết tay tiếng Việt trên giấy và thấy kết quả OCR. Khi hủy chụp, văn bản đang chỉnh sửa vẫn được giữ. Khi ảnh không có chữ hoặc đọc thất bại, ứng dụng hướng dẫn chụp lại.
- Người dùng xem văn bản OCR gốc, áp dụng từng gợi ý chính tả hoặc tự sửa, rồi sao chép kết quả. Gợi ý tận dụng cụm từ trong câu và giữ nguyên văn bản bên ngoài vùng sửa.
- Nhóm đo tỷ lệ lỗi ký tự (CER) trên tối thiểu 30 ảnh có bản chép đáp án từ nhiều kiểu viết. Ghi kết quả OCR gốc và kết quả sau khi duyệt gợi ý.
- Bộ kiểm thử chính tả có tối thiểu 20 ca gồm lỗi dấu, lỗi theo ngữ cảnh, câu đúng và tên riêng. Ghi tỷ lệ gợi ý đúng và tỷ lệ báo sai trên câu đúng.
- `dart format`, `flutter analyze` và `flutter test` đạt trước khi đóng gói. Nhóm ghi thiết bị Android và điều kiện chụp đã dùng để kiểm thử.
