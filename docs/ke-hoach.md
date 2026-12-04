# Kế hoạch đồ án cho hai thành viên

**Mục tiêu demo** — Viết tiếng Việt bằng ngón tay hoặc bút trên màn hình Android, nhận văn bản, xem và áp dụng gợi ý chính tả, sửa tay nếu cần, rồi sao chép kết quả. Người dùng có thể dịch văn bản đã duyệt sang tiếng Anh.

Kế hoạch dự kiến bốn tuần kể từ lúc nhóm bắt đầu. Hai thành viên có thể dùng dịch vụ giả lập dựa trên các giao diện Dart chung để làm song song trong hai tuần đầu.

| Tuần | Thành viên 1 · Nhận diện và Android | Thành viên 2 · Chính tả và kết quả | Mốc bàn giao |
| --- | --- | --- | --- |
| 1 | Làm canvas, ghi tọa độ và thời gian, hoàn tác và xóa. Thử tải mô hình `vi` trên Android. | Chuẩn bị từ điển nhỏ có nguồn rõ ràng. Tạo màn hình kết quả với dữ liệu giả và bộ ca có dấu, dấu câu và tên riêng. | Canvas trả danh sách nét. Màn hình kết quả nhận được một chuỗi đầu vào. |
| 2 | Viết adapter ML Kit, hiển thị trạng thái tải mô hình và thử nhận diện ngoại tuyến sau khi tải. | Viết bộ gợi ý ưu tiên biến thể dấu và từ gần đúng. Hỗ trợ duyệt hoặc bỏ qua từng gợi ý và sửa bằng bàn phím. | Hai phần chạy riêng với dữ liệu mẫu. Hai thành viên review giao diện tích hợp. |
| 3 | Nối canvas, kết quả nhận diện và màn hình sửa. Thu thập mẫu viết từ cả hai thành viên. | Dịch Việt → Anh bằng `google_mlkit_translation`. Hiển thị tiến trình tải mô hình, lỗi mạng và nút thử lại. | Chạy toàn bộ luồng trên Android từ nét viết đến bản dịch. |
| 4 | Đo chất lượng nhận diện, sửa lỗi, tạo APK và kiểm tra trên thiết bị demo. | Đo số gợi ý đúng và số gợi ý sai trên mẫu sạch. Viết báo cáo kết quả và kịch bản trình bày. | Có APK demo, kết quả đo, các giới hạn đã quan sát và kịch bản trình bày. |

## Tiêu chí nghiệm thu

- Canvas cho phép viết, hoàn tác, xóa và báo trạng thái khi tải mô hình. Luồng vẫn nhận diện được khi ngoại tuyến sau khi đã tải mô hình `vi`.
- Người dùng xem văn bản gốc, xem từng gợi ý, áp dụng hoặc bỏ qua, sửa tay và sao chép văn bản cuối. Luồng giữ nguyên dấu câu, khoảng trắng và kiểu viết hoa ngoài vùng được sửa.
- Dịch Việt → Anh dùng văn bản hiện tại sau khi người dùng duyệt. Nếu thiếu mô hình hoặc mất mạng khi tải, ứng dụng vẫn giữ nội dung đã nhập và cho thử lại.
- Hai thành viên kiểm thử trên một thiết bị Android thật hoặc máy ảo có Google APIs. Nhóm dùng tối thiểu 30 mẫu viết tay có đáp án, ghi tỷ lệ lỗi ký tự (CER) trước và sau khi duyệt gợi ý. Bộ kiểm thử chính tả có tối thiểu 20 ca gồm lỗi dấu, sai ký tự, tên riêng và câu đúng để đo gợi ý sai.
- `flutter analyze` và `flutter test` chạy đạt trước khi đóng gói. APK và hướng dẫn demo nêu rõ bước tải mô hình lần đầu.
