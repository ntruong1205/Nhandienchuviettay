import 'dart:async';

import '../domain/photo_text_recognizer.dart';

/// Bọc một [PhotoTextRecognizer] bằng hàng đợi FIFO: mỗi lần [recognize] chỉ bắt đầu
/// khi lần trước đã hoàn tất, thành công hay lỗi.
///
/// Dùng khi nhiều nơi cùng gọi một nhận dạng dùng chung (chụp ảnh và quét trực tiếp),
/// để không chạy song song trên cùng phiên mô hình. Lỗi của một lần không chặn và không
/// làm hỏng các lần sau; mỗi lần gọi nhận đúng kết quả hoặc lỗi của chính nó.
final class SerializedPhotoTextRecognizer implements PhotoTextRecognizer {
  SerializedPhotoTextRecognizer(this._inner);

  final PhotoTextRecognizer _inner;

  /// Hoàn tất khi mọi lần gọi trước đó đã xong. Không bao giờ báo lỗi.
  Future<void> _tail = Future<void>.value();

  @override
  Future<String> recognize(String imagePath) {
    final result = _tail.then((_) => _inner.recognize(imagePath));
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}
