import 'package:flutter/material.dart';

import 'app/handwriting_app.dart';
import 'features/recognition/data/document_scanner_photo_source.dart';
import 'features/recognition/data/image_picker_photo_source.dart';
import 'features/recognition/data/ml_kit_photo_text_recognizer.dart';
import 'features/recognition/data/ocr_pipeline_options.dart';
import 'features/recognition/data/ocr_timing_metrics.dart';
import 'features/recognition/data/vietocr_onnx_engine.dart';
import 'features/recognition/data/vietocr_photo_text_recognizer.dart';
import 'features/recognition/domain/photo_text_recognizer.dart';
import 'features/spelling/data/hybrid_offline_spelling_corrector.dart';
import 'features/spelling/data/onnx_spelling_corrector.dart';
import 'features/spelling/data/onnx_spelling_engine.dart';
import 'features/spelling/data/vietnamese_spelling_corrector.dart';

void main() {
  runApp(
    HandwritingApp(
      photos: DocumentScannerPhotoSource(fallback: ImagePickerPhotoSource()),
      recognizer: buildVietOcrRecognizer(
        runtime: FlutterVietOcrOnnxRuntime(),
        fallback: MlKitPhotoTextRecognizer(),
        options: OcrPipelineOptions.fromEnvironment(),
        onMetrics: logOcrMetrics,
      ),
      corrector: HybridOfflineSpellingCorrector(
        ruleCorrector: const VietnameseSpellingCorrector(),
        aiCorrector: OnnxSpellingCorrector(
          runtime: FlutterOnnxSpellingRuntime(),
        ),
      ),
    ),
  );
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
