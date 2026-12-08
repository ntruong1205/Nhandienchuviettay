import 'package:flutter/material.dart';

import 'app/handwriting_app.dart';
import 'features/recognition/data/document_scanner_photo_source.dart';
import 'features/recognition/data/image_picker_photo_source.dart';
import 'features/recognition/data/ml_kit_photo_text_recognizer.dart';
import 'features/recognition/data/vietocr_onnx_engine.dart';
import 'features/recognition/data/vietocr_photo_text_recognizer.dart';
import 'features/spelling/data/hybrid_offline_spelling_corrector.dart';
import 'features/spelling/data/onnx_spelling_corrector.dart';
import 'features/spelling/data/onnx_spelling_engine.dart';
import 'features/spelling/data/vietnamese_spelling_corrector.dart';

void main() {
  runApp(
    HandwritingApp(
      photos: DocumentScannerPhotoSource(fallback: ImagePickerPhotoSource()),
      recognizer: VietOcrPhotoTextRecognizer(
        runtime: FlutterVietOcrOnnxRuntime(),
        fallback: MlKitPhotoTextRecognizer(),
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
