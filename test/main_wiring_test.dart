import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/recognition/data/ocr_pipeline_options.dart';
import 'package:nhandienchuviettay/features/recognition/data/vietocr_onnx_engine.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';
import 'package:nhandienchuviettay/main.dart';

void main() {
  test('buildVietOcrRecognizer forwards the given options (explicit 0 disables splitting)', () {
    final runtime = _NoopRuntime();
    final fallback = _NoopFallback();
    final off = buildVietOcrRecognizer(
      runtime: runtime,
      fallback: fallback,
      options: const OcrPipelineOptions(maxLineAspect: 0),
    );
    final on = buildVietOcrRecognizer(
      runtime: runtime,
      fallback: fallback,
      options: const OcrPipelineOptions(maxLineAspect: 16),
    );
    expect(off.options.maxLineAspect, 0);
    expect(on.options.maxLineAspect, 16);
  });

  test('main.dart passes OcrPipelineOptions.fromEnvironment() to the recognizer', () {
    // Source-level wiring check: if main stops passing the environment options,
    // the --dart-define=OCR_MAX_LINE_ASPECT=0 switch silently stops working.
    final source = File('lib/main.dart').readAsStringSync();
    expect(source, contains('options: OcrPipelineOptions.fromEnvironment(),'));
    expect(source, contains('buildVietOcrRecognizer('));
  });
}

final class _NoopRuntime implements VietOcrOnnxRuntime {
  @override
  Future<Float32List> runDetector(
    Float32List input,
    int height,
    int width,
  ) async => Float32List(height * width);

  @override
  Future<String> recognizeLine(Float32List lineTensor, int width) async => '';

  @override
  Future<void> dispose() async {}
}

final class _NoopFallback implements PhotoTextRecognizer {
  @override
  Future<String> recognize(String imagePath) async => '';
}
