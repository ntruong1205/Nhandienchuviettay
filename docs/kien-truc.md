# Kiến trúc OCR ảnh và sửa chính tả

```text
Camera → Ảnh chụp → OCR chữ Latin → Văn bản OCR gốc
                                          ↓
                              Gợi ý theo cụm từ trong câu
                                          ↓
                              Duyệt, sửa tay và sao chép
```

| Thành phần | Vị trí | Phụ trách |
| --- | --- | --- |
| Chụp ảnh và đọc chữ từ ảnh | `lib/features/recognition/` | Thành viên 1 |
| Quy tắc ngữ cảnh và gợi ý chính tả | `lib/features/spelling/` | Thành viên 2 |
| Màn hình OCR và chỉnh sửa | `lib/app/` | Thành viên 1, thành viên 2 review |

## Giao diện tích hợp

- `PhotoSource.takePhoto` mở camera hệ thống, trả đường dẫn ảnh tạm hoặc `null` khi người dùng hủy. `recoverPhoto` khôi phục ảnh nếu Android tái tạo activity khi camera mở. Dịch vụ dùng `image_picker`. [Hướng dẫn khôi phục dữ liệu của plugin](https://pub.dev/packages/image_picker#handling-mainactivity-destruction-on-android)
- `PhotoTextRecognizer.recognize` nhận đường dẫn ảnh và trả văn bản mà ML Kit đọc được. Adapter tạo `InputImage` từ file và dùng `TextRecognitionScript.latin`. Google liệt kê tiếng Việt trong nhóm Latin được hỗ trợ. Nhóm cần đo riêng chất lượng trên ảnh chữ viết tay. [Ngôn ngữ OCR của ML Kit](https://developers.google.com/ml-kit/vision/text-recognition/v2/languages?hl=vi)
- `SpellingCorrector.suggest` nhận văn bản đang chỉnh sửa. Mỗi gợi ý chỉ định vùng cần thay bằng cặp chỉ số UTF-16 theo quy ước `String` của Dart, gồm `start` và loại trừ `end`. Các vùng gợi ý được sắp xếp theo vị trí và không chồng nhau. Màn hình tính lại gợi ý sau khi áp dụng.
- Bộ chính tả dùng quy tắc cụm từ viết bằng Dart. Một gợi ý có thể sửa nhiều tiếng trong cùng cụm, giữ khoảng trắng và kiểu viết hoa nhất quán. Ví dụ, quy tắc “học xinh” đề xuất “học sinh”, còn từ “xinh” trong “rất xinh” được giữ nguyên.
- Ứng dụng giữ bản OCR gốc để đối chiếu. Ảnh được xử lý trên thiết bị và lưu tạm bởi plugin camera. Widget test dùng camera và OCR giả để kiểm tra luồng, còn thử nghiệm trên Android kiểm tra chất lượng OCR thật.

## Mở rộng và đánh giá

- Ưu tiên thử ảnh nét đậm, có ánh sáng đều, góc chụp thẳng. Thu thập thêm ảnh thiếu sáng, ảnh nghiêng và nhiều kiểu nét để biết trường hợp nào cần chụp lại. [Yêu cầu chất lượng ảnh của ML Kit](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)
- Bổ sung quy tắc hoặc cách xếp hạng ứng viên dựa trên các tiếng lân cận. Đo cả gợi ý đúng và gợi ý sai, đặc biệt với câu đã đúng và tên riêng.
