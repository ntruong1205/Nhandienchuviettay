import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/text_translator.dart';

/// Trạng thái dịch của văn bản đang hiện: công tắc bật/tắt và kết quả của lần dịch mới nhất.
///
/// Mỗi lần văn bản đổi, mọi lần dịch đang chạy bị bỏ qua: chỉ kết quả của lần mới nhất được giữ.
/// Trạng thái chỉ nằm trong bộ nhớ của màn hình, không lưu lại.
///
/// [textChanged] có thể gọi trong lúc dựng widget cha nên không thông báo đồng bộ;
/// widget gọi nó tự dựng lại sau đó. Chỉ kết quả đến sau và [setEnabled] mới thông báo.
final class TranslationSession extends ChangeNotifier {
  TranslationSession({required this.translator});

  final TextTranslator translator;
  bool _enabled = false;
  bool _disposed = false;
  String _text = '';
  int _requestId = 0;
  bool _translating = false;
  TranslationResult? _result;

  bool get enabled => _enabled;

  bool get isTranslating => _translating;

  /// Kết quả của lần dịch mới nhất với văn bản hiện tại; null khi chưa có hoặc công tắc tắt.
  TranslationResult? get result => _result;

  /// Bật hoặc tắt. Bật thì dịch văn bản đang có; tắt thì bỏ kết quả và mọi lần dịch đang chạy.
  void setEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    _requestId++;
    _translating = false;
    _result = null;
    if (value) _request();
    _notify();
  }

  /// Văn bản đổi (hoặc được gán lần đầu). Văn bản giống lần trước thì không làm gì.
  void textChanged(String text) {
    if (text == _text) return;
    _text = text;
    _requestId++;
    _translating = false;
    _result = null;
    if (_enabled) _request();
  }

  void _request() {
    final text = _text;
    _translating = false;
    _result = null;
    if (text.trim().isEmpty) return;
    final id = _requestId;
    _translating = true;
    unawaited(
      Future<TranslationResult>.sync(() => translator.translate(text))
          .catchError((Object error) => TranslationFailed(error))
          .then((result) => _complete(id, result)),
    );
  }

  void _complete(int id, TranslationResult result) {
    // Lần dịch cũ (văn bản đã đổi hoặc công tắc đã tắt) bị bỏ.
    if (_disposed || id != _requestId) return;
    _translating = false;
    _result = result;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
