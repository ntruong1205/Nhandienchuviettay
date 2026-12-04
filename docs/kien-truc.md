# Kiến trúc và giao diện tích hợp

## Luồng xử lý

```text
Canvas → Nét viết → Nhận diện vi → Văn bản gốc → Gợi ý chính tả
                                                       ↓
                                       Người dùng duyệt và sửa tay
                                                       ↓
                                         Sao chép hoặc dịch sang Anh
```

| Thành phần | Vị trí | Phụ trách |
| --- | --- | --- |
| Canvas và adapter Digital Ink | `lib/features/recognition/` | Thành viên 1 |
| Từ điển, gợi ý và giao diện duyệt | `lib/features/spelling/` | Thành viên 2 |
| Adapter dịch và quản lý mô hình dịch | `lib/features/translation/` | Thành viên 2 |
| Màn hình và kết nối dịch vụ | `lib/app/` | Thành viên 1, thành viên 2 review |

## Quy ước chung

- Các giao diện Dart trong thư mục `domain/` cho phép widget dùng dịch vụ giả khi kiểm thử. Mỗi adapter gọi plugin ML Kit trong thư mục của tính năng tương ứng.
- `HandwritingRecognizer.recognize` nhận danh sách nét theo thứ tự vẽ. Mỗi điểm có tọa độ theo pixel logic của canvas và thời gian tính bằng mili giây từ lúc bắt đầu phiên viết. Gọi `prepareModel` khi cần tải mô hình và `close` khi giải phóng dịch vụ. Dữ liệu rỗng trả danh sách ứng viên rỗng.
- `SpellingCorrector.suggest` nhận nội dung hiện tại và trả gợi ý theo thứ tự vị trí, với các vùng không chồng nhau. Chỉ số `start` được tính theo UTF-16 của `String` trong Dart và `end` là vị trí ngay sau vùng sửa. Nếu cần chuẩn hóa Unicode để tra từ, adapter vẫn phải trả vị trí theo chuỗi gốc. Khi người dùng áp dụng một gợi ý hoặc sửa tay, tính lại gợi ý cho văn bản mới.
- `TextTranslator.translateToEnglish` nhận văn bản hiện tại đã được người dùng duyệt. Giữ trạng thái tải mô hình dịch riêng với trạng thái nhận diện. Gọi `close` khi giải phóng dịch vụ.

## Chọn thư viện

- Google ML Kit Digital Ink Recognition nhận các điểm của nét viết và có mô hình tiếng Việt `vi`. Bản đầu ưu tiên nhập bằng canvas trên Android. Nhận diện từ ảnh chụp và thiết lập iOS có thể được đánh giá sau mốc demo. [Mô hình Digital Ink của Google](https://developers.google.com/ml-kit/vision/digital-ink-recognition/base-models)
- Bộ gợi ý chính tả chạy bằng Dart với từ điển có nguồn rõ ràng. Dùng một tập mẫu riêng để đánh giá khả năng nhận diện tên riêng, từ hợp lệ và lỗi dấu.
- `google_mlkit_translation` phụ trách dịch sau khi duyệt. Cả mô hình nhận diện và mô hình dịch cần mạng để tải lần đầu. [Tài liệu ML Kit Translation](https://developers.google.com/ml-kit/language/translation)
