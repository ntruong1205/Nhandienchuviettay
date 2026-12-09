import 'dart:async';

import 'package:nhandienchuviettay/features/translation/domain/text_translator.dart';

/// Dịch giả cho test. Mỗi lần [translate] được ghi vào [calls].
///
/// Nếu [respond] có giá trị thì trả về nó ngay. Nếu không, lần gọi chờ đến khi test
/// gọi [complete] với đúng chỉ số lần gọi (bắt đầu từ 0), nên test kiểm soát được
/// thứ tự kết quả đến muộn mà không cần timer.
final class FakeTextTranslator implements TextTranslator {
  FakeTextTranslator({this.respond});

  final Future<TranslationResult> Function(String text)? respond;

  final List<String> calls = [];
  final List<Completer<TranslationResult>> _pending = [];

  @override
  Future<TranslationResult> translate(String text) {
    calls.add(text);
    final respond = this.respond;
    if (respond != null) return respond(text);
    final completer = Completer<TranslationResult>();
    _pending.add(completer);
    return completer.future;
  }

  /// Hoàn tất lần dịch thứ [callIndex] (chỉ dùng khi không có [respond]).
  void complete(int callIndex, TranslationResult result) {
    _pending[callIndex].complete(result);
  }
}
