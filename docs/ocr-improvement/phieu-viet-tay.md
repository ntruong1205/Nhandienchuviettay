# Phiếu viết tay cho bộ đo OCR

Phiếu này dùng để tạo bộ ảnh chữ viết tay thật, đo bằng `tools/benchmark_ocr.py`.
Sinh tự động bởi `tools/make_vi_coverage_set.py --write-sheet`; không sửa tay phần danh sách câu.

## 1. Danh sách cần viết tay

Mỗi dòng viết đúng từng chữ, giữ nguyên dấu thanh. Các dòng luyện dấu cuối phiếu
là để phủ đủ chữ có dấu, viết đúng thứ tự và khoảng cách như trong phiếu.

1. Hôm nay trời mưa nhỏ, em mang theo áo khoác và ô đi học sớm.
2. Bà ngoại thường kể chuyện về những ngày còn ở quê, nơi có cánh đồng lúa xanh mướt và dòng sông hiền hòa.
3. Thầy giáo dặn chúng em viết chữ đều nét, giữ vở sạch và ngồi thẳng lưng khi làm bài tập về nhà.
4. Ở chợ Bến Thành, người bán hàng vui vẻ mời khách mua rau củ, trái cây tươi ngon từ các vùng quê.
5. Đường phố Hà Nội buổi sáng đông đúc xe cộ, tiếng chuông xe đạp vang lên giữa phố cổ yên bình.
6. Chị Thủy học nấu món phở bò, chị nói rằng nước dùng phải trong và được ninh kỹ trong nhiều giờ liền.
7. Ngày mai cả lớp sẽ đi tham quan bảo tàng, mỗi học sinh cần chuẩn bị bút chì, giấy nháp và một chai nước.
8. Mẹ dặn con nhớ ăn đủ rau xanh, uống nhiều nước và đi ngủ đúng giờ để sức khỏe luôn tốt.
9. Khi viết tay, người ta cần giữ tư thế ngồi thoải mái, cầm bút nhẹ tay và viết từng dòng thẳng hàng.
10. Cuối tuần, gia đình tôi thường đạp xe ra bờ hồ, ngắm hoàng hôn và trò chuyện về những dự định trong tương lai.
11. Tiếng sáo trúc vọng qua mái đình làng, khiến ai đi ngang cũng phải dừng chân lắng nghe một lúc.
12. Quê hương là nơi con người được sinh ra, lớn lên và giữ mãi những kỷ niệm đẹp về tuổi thơ.
13. Cô giáo kiểm tra bài viết của từng bạn, khen những bài viết cẩn thận và góp ý nhẹ nhàng cho bài còn ngắn.
14. Ngoài trời mưa phùn, trong quán cà phê nhỏ ven đường có chàng trai đang đọc sách và uống trà gừng.
15. Giữa ngày hè oi ả, một cơn mưa rào bất chợt kéo về, làm mát cả con phố đang nóng như đổ lửa.
16. Dưới ánh đèn vàng, mẹ vá lại chiếc áo cũ cho em, mũi kim lướt nhẹ trên vải như đang kể chuyện.
17. Mèo con nằm ngủ dưới bóng cây, vẫn chưa chịu dậy dù nắng đã lên cao.
18. Nếu ai hỏi lẽ phải, cô ấy sẽ nói thẳng và không ngần ngại dẫn chứng rõ ràng.
19. Bạn Mỹ kể rằng tỷ số trận đấu hôm qua thật sát sao, còn quận lỵ thì vẫn chưa xem.
20. Ngày xưa, cả làng cùng nhau sửa lại cây cầu tre, mỗi người góp một tay để sự việc được hoàn thành.
21. Mặt bàn gỗ nhẵn bóng được lau bằng khăn ẩm, chiếc bình hoa đặt giữa phòng trông thật ấm cúng.
22. Trong trò chơi chẵn lẻ, các bạn nhỏ reo hò thích thú, tiếng cười vang cả sân đình làng.
23. Chị Hằng xếp sách vở gọn gàng, rồi nhắc em trai đừng quên mang theo bút, thước và tập vở ô ly.
24. Ông Ẩn ở đầu làng nổi tiếng hiền lành, ông hay mang rau xanh và trái chín biếu hàng xóm.
25. CHIM ÉN BAY LƯỢN TRÊN BẦU TRỜI, BÉ ĐỨNG DƯỚI MÁI HIÊN.
26. ĐỊA CHỈ: SỐ 12 ĐƯỜNG LÊ LỢI, PHƯỜNG ĐỒNG XUÂN, QUẬN HOÀN KIẾM.
27. MỸ THUẬT VÀ TỶ LỆ TỴ TRONG BÀI TẬP CHỮ ĐẸP.
28. GIỮ GÌN CHIẾC VÕ CŨ, ĐỒNG HỒ TỦ GỖ VẪN NGUYÊN VẸN.
29. ỨNG DỤNG NHẬN DIỆN CHỮ VIẾT TAY, HỖ TRỢ ĐỌC TỪ ẢNH CHỤP.
30. ã ă ẵ é ẻ ễ í ỉ ĩ õ ỡ ụ ứ ử ự ý ỳ ỷ ỹ ỵ Á Ả Ã Ạ
31. Ă Ắ Ằ Ẳ Ẵ Ặ Â Ấ Ầ Ẩ Ẫ E É È Ẻ Ẽ Ẹ Ề Ể Ễ Ệ Í Ì Ỉ
32. Ĩ Ị O Ó Ò Ỏ Õ Ọ Ô Ố Ổ Ỗ Ộ Ơ Ớ Ở Ỡ Ú Ù Ủ Ũ Ụ Ứ Ừ
33. Ử Ự Ý Ỳ Ỷ Ỹ Ỵ K Q S X ễ ỉ ĩ õ ỡ ụ ý ỳ ỵ Á Ả Ã Ạ
34. Ă Ắ Ằ Ẳ Ẵ Ặ Â Ấ Ầ Ẩ Ẫ E È Ẻ Ẽ Ề Ể Ễ Í Ì Ỉ Ĩ Ị Ó
35. Ò Ỏ Õ Ọ Ô Ố Ổ Ộ Ơ Ớ Ở Ỡ Ú Ù Ủ Ũ Ừ Ử Ự Ý Ỳ Ỷ Ỹ Ỵ
36. S X ễ ỉ ĩ ỡ ụ ỳ Ã Ạ Ă Ắ Ằ Ẳ Ẵ Ặ Ấ E È Ẻ Ẽ Ề Ể Ễ
37. Í Ĩ Ó Ò Ỏ Ổ Ộ Ơ Ỡ Ú Ù Ử Ự Ý Ỳ

## 2. Điều kiện cần chụp

| Điều kiện trong manifest | Cách chụp | Ghi chú |
| --- | --- | --- |
| `clear` (thẳng) | Chụp vuông góc, đủ sáng, khung hình chứa trọn tờ giấy. | Ghi `condition` là `clear` |
| `tilt` (nghiêng) | Điện thoại nghiêng tự nhiên khoảng 3 đến 8 độ so với trang giấy. | Ghi `condition` là `tilt` |
| `dim` (thiếu sáng) | Tắt bớt đèn, chụp trong phòng hơi tối, không dùng đèn flash. | Ghi `condition` là `dim` |
| `grid` (vở ô ly) | Viết trên vở ô ly, chụp cả đường kẻ ô. | Ghi `condition` là `grid` |
| `long_line` (dòng dài) | Viết hai câu nối liền thành một dòng, tổng từ 90 ký tự trở lên. | Ghi `condition` là `long_line` |

## 3. Manifest mẫu (điền sẵn `ground_truth`)

Thay `writer` bằng tên viết tắt của người viết. Đường dẫn ảnh là thư mục `datasets/ocr_eval/images/`.

```json
[
  {
    "id": "hw_001",
    "image": "images/hw_001.jpg",
    "ground_truth": "Hôm nay trời mưa nhỏ, em mang theo áo khoác và ô đi học sớm.",
    "condition": "clear",
    "writer": "tv1"
  },
  {
    "id": "hw_002",
    "image": "images/hw_002.jpg",
    "ground_truth": "Bà ngoại thường kể chuyện về những ngày còn ở quê, nơi có cánh đồng lúa xanh mướt và dòng sông hiền hòa.",
    "condition": "grid",
    "writer": "tv1"
  },
  {
    "id": "hw_003",
    "image": "images/hw_003.jpg",
    "ground_truth": "Thầy giáo dặn chúng em viết chữ đều nét, giữ vở sạch và ngồi thẳng lưng khi làm bài tập về nhà.",
    "condition": "dim",
    "writer": "tv1"
  }
]
```
