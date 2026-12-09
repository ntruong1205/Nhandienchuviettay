import 'package:flutter/foundation.dart';

import '../features/recognition/data/document_scanner_photo_source.dart';
import '../features/recognition/data/image_picker_photo_source.dart';
import '../features/recognition/data/ml_kit_photo_text_recognizer.dart';
import '../features/recognition/data/ocr_pipeline_options.dart';
import '../features/recognition/data/ocr_timing_metrics.dart';
import '../features/recognition/data/vietocr_onnx_engine.dart';
import '../features/recognition/data/vietocr_photo_text_recognizer.dart';
import '../features/recognition/domain/photo_text_recognizer.dart';
import '../features/spelling/data/hybrid_offline_spelling_corrector.dart';
import '../features/spelling/data/onnx_spelling_corrector.dart';
import '../features/spelling/data/onnx_spelling_engine.dart';
import '../features/spelling/data/vietnamese_spelling_corrector.dart';
import '../features/spelling/domain/spelling_corrector.dart';
import '../features/translation/data/ml_kit_text_translator.dart';
import '../features/translation/domain/text_translator.dart';

/// The collaborators [HandwritingOcrPage] needs.
final class HandwritingOcrDependencies {
  const HandwritingOcrDependencies({
    required this.photos,
    required this.recognizer,
    required this.corrector,
    this.translator,
  });

  /// Builds the dependencies used by the production app.
  ///
  /// [options] defaults to [OcrPipelineOptions.fromEnvironment], so the
  /// `OCR_*` `--dart-define` switches keep working. The translator is the
  /// on-device ML Kit one (Vietnamese to English); its model downloads on first use.
  factory HandwritingOcrDependencies.production({OcrPipelineOptions? options}) {
    return HandwritingOcrDependencies(
      photos: DocumentScannerPhotoSource(fallback: ImagePickerPhotoSource()),
      recognizer: buildVietOcrRecognizer(
        runtime: FlutterVietOcrOnnxRuntime(),
        fallback: MlKitPhotoTextRecognizer(),
        options: options ?? OcrPipelineOptions.fromEnvironment(),
        onMetrics: logOcrMetrics,
      ),
      corrector: HybridOfflineSpellingCorrector(
        ruleCorrector: const VietnameseSpellingCorrector(),
        aiCorrector: OnnxSpellingCorrector(
          runtime: FlutterOnnxSpellingRuntime(),
        ),
      ),
      translator: MlKitTextTranslator(),
    );
  }

  final PhotoSource photos;
  final PhotoTextRecognizer recognizer;
  final SpellingCorrector corrector;

  /// Bộ dịch tùy chọn; null thì không có công tắc dịch.
  final TextTranslator? translator;
}

/// Builds the app's VietOCR recognizer with the given pipeline options.
VietOcrPhotoTextRecognizer buildVietOcrRecognizer({
  required VietOcrOnnxRuntime runtime,
  required PhotoTextRecognizer fallback,
  required OcrPipelineOptions options,
  OcrMetricsCallback? onMetrics,
}) {
  return VietOcrPhotoTextRecognizer(
    runtime: runtime,
    fallback: fallback,
    options: options,
    onMetrics: onMetrics,
  );
}

/// Prints one `[VietOcrMetrics]` line per recognition, in every build mode
/// (without a callback the recognizer prints only in debug builds).
void logOcrMetrics(OcrTimingSnapshot snapshot) {
  debugPrint(snapshot.toLogLine());
}
