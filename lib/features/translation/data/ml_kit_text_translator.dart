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

/// Dịch trên máy bằng ML Kit. Mô hình ngôn ngữ được tải lần đầu (cần mạng).
final class MlKitTextTranslator implements TextTranslator {
  MlKitTextTranslator({
    this.source = kTranslationSourceLanguage,
    this.target = kTranslationTargetLanguage,
    @visibleForTesting this.backendFactory,
  });

  final TranslateLanguage source;
  final TranslateLanguage target;

  @visibleForTesting
  final OnDeviceTranslationBackend Function()? backendFactory;
  OnDeviceTranslationBackend? _backend;
  bool _modelsReady = false;

  OnDeviceTranslationBackend _createBackend() {
    final factory = backendFactory;
    return factory != null
        ? factory()
        : _PluginTranslationBackend(source: source, target: target);
  }

  @override
  Future<TranslationResult> translate(String text) async {
    if (text.trim().isEmpty) return const TranslationOk('');
    try {
      final backend = _backend ??= _createBackend();
      if (!_modelsReady) {
        if (!await _ensureModels(backend)) {
          return const TranslationNeedsModelDownload();
        }
        _modelsReady = true;
      }
      return TranslationOk(await backend.translateText(text));
    } catch (error) {
      return TranslationFailed(error);
    }
  }

  /// Trả về false khi có mô hình chưa có và không tải được (thường do không có mạng).
  /// Lỗi khi kiểm tra mô hình không nằm ở đây: nó đi lên [translate] và thành [TranslationFailed].
  Future<bool> _ensureModels(OnDeviceTranslationBackend backend) async {
    for (final code in {source.bcpCode, target.bcpCode}) {
      if (await backend.isModelDownloaded(code)) continue;
      try {
        if (!await backend.downloadModel(code)) return false;
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  /// Đóng bộ dịch của ML Kit nếu đã tạo. Gọi khi không dùng nữa.
  Future<void> dispose() async {
    final backend = _backend;
    _backend = null;
    _modelsReady = false;
    if (backend != null) await backend.close();
  }
}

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
