import 'package:flutter/foundation.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import '../domain/text_translator.dart';

/// Ngôn ngữ nguồn của bản dịch. Giả định A1 (tiếng Việt sang tiếng Anh) chưa được người dùng xác nhận.
/// Đổi ngôn ngữ chỉ cần sửa hai hằng số này.
const TranslateLanguage kTranslationSourceLanguage =
    TranslateLanguage.vietnamese;

/// Ngôn ngữ đích của bản dịch. Xem [kTranslationSourceLanguage].
const TranslateLanguage kTranslationTargetLanguage = TranslateLanguage.english;

/// Điểm nối tới ML Kit, tách ra để test logic quyết định mà không cần plugin thật.
abstract interface class OnDeviceTranslationBackend {
  Future<bool> isModelDownloaded(String bcpCode);

  /// Trả về true khi mô hình đã sẵn sàng; ném lỗi khi không tải được.
  Future<bool> downloadModel(String bcpCode);

  Future<String> translateText(String text);

  Future<void> close();
}

/// Dịch trên máy bằng ML Kit. Hai mô hình (tiếng Việt và tiếng Anh) được tải lần đầu, mặc định chỉ qua Wi-Fi.
final class MlKitTextTranslator implements TextTranslator {
  MlKitTextTranslator({
    this.source = kTranslationSourceLanguage,
    this.target = kTranslationTargetLanguage,
    @visibleForTesting this.backendFactory,
  });

  final TranslateLanguage source;
  final TranslateLanguage target;

  /// Dựng điểm nối ML Kit; test truyền bản giả. Null thì dùng plugin thật.
  @visibleForTesting
  final OnDeviceTranslationBackend Function()? backendFactory;

  OnDeviceTranslationBackend? _backend;
  bool _modelsReady = false;

  /// Lần chuẩn bị mô hình đang chạy. Các lần dịch đồng thời chờ chung nó, nên chỉ có một đợt tải.
  /// Khi xong (thành công hoặc thất bại) thì được xoá, để lần sau thử lại.
  Future<bool>? _preparing;

  /// Sau [dispose] thì mọi lần dịch đều thất bại và không mở điểm nối mới.
  bool _disposed = false;

  OnDeviceTranslationBackend _createBackend() {
    final factory = backendFactory;
    return factory != null
        ? factory()
        : _PluginTranslationBackend(source: source, target: target);
  }

  @override
  Future<TranslationResult> translate(String text) async {
    if (text.trim().isEmpty) return const TranslationOk('');
    if (_disposed) return _disposedFailure();
    try {
      final backend = _backend ??= _createBackend();
      if (!_modelsReady) {
        final ready = await (_preparing ??= _prepareModels(backend));
        if (_disposed) return _disposedFailure();
        if (!ready) return const TranslationNeedsModelDownload();
      }
      final translated = await backend.translateText(text);
      if (_disposed) return _disposedFailure();
      return TranslationOk(translated);
    } catch (error) {
      return TranslationFailed(error);
    }
  }

  Future<bool> _prepareModels(OnDeviceTranslationBackend backend) async {
    try {
      final ready = await _ensureModels(backend);
      if (ready && !_disposed) _modelsReady = true;
      return ready;
    } finally {
      _preparing = null;
    }
  }

  /// Trả về false khi có mô hình chưa có và không tải được (thường do không có mạng).
  /// Lỗi khi kiểm tra mô hình không nằm ở đây: nó đi lên [translate] và thành [TranslationFailed].
  Future<bool> _ensureModels(OnDeviceTranslationBackend backend) async {
    for (final code in {source.bcpCode, target.bcpCode}) {
      if (_disposed) return false;
      if (await backend.isModelDownloaded(code)) continue;
      try {
        if (!await backend.downloadModel(code)) return false;
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  /// Đóng bộ dịch của ML Kit nếu đã tạo. Sau đó bộ dịch này không dùng lại được.
  Future<void> dispose() async {
    _disposed = true;
    _modelsReady = false;
    _preparing = null;
    final backend = _backend;
    _backend = null;
    if (backend != null) await backend.close();
  }
}

TranslationResult _disposedFailure() =>
    TranslationFailed(StateError('MlKitTextTranslator đã được dispose'));

/// Điểm nối thật: [OnDeviceTranslator] và [OnDeviceTranslatorModelManager] của plugin.
final class _PluginTranslationBackend implements OnDeviceTranslationBackend {
  _PluginTranslationBackend({
    required TranslateLanguage source,
    required TranslateLanguage target,
  }) : _translator = OnDeviceTranslator(
         sourceLanguage: source,
         targetLanguage: target,
       );

  final OnDeviceTranslator _translator;
  final OnDeviceTranslatorModelManager _models =
      OnDeviceTranslatorModelManager();

  @override
  Future<bool> isModelDownloaded(String bcpCode) =>
      _models.isModelDownloaded(bcpCode);

  @override
  Future<bool> downloadModel(String bcpCode) => _models.downloadModel(bcpCode);

  @override
  Future<String> translateText(String text) => _translator.translateText(text);

  @override
  Future<void> close() => _translator.close();
}
