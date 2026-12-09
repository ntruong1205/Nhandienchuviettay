import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/recognition/data/ocr_pipeline_options.dart';
import 'package:nhandienchuviettay/features/recognition/data/ocr_timing_metrics.dart';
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

  test('buildVietOcrRecognizer forwards onMetrics to the recognizer', () {
    void sink(OcrTimingSnapshot snapshot) {}
    final recognizer = buildVietOcrRecognizer(
      runtime: _NoopRuntime(),
      fallback: _NoopFallback(),
      options: const OcrPipelineOptions(),
      onMetrics: sink,
    );
    expect(recognizer.onMetrics, same(sink));
  });

  test('logOcrMetrics prints the metrics line through debugPrint', () {
    final printed = _captureDebugPrint();
    logOcrMetrics(_snapshot(totalMs: 42, usedFallback: false));
    expect(printed, hasLength(1));
    expect(printed.single, startsWith('[VietOcrMetrics] total=42ms'));
    expect(printed.single, endsWith('fallback=false'));
  });

  test('a recognizer built with logOcrMetrics prints the line on the fallback path', () async {
    final printed = _captureDebugPrint();
    final recognizer = buildVietOcrRecognizer(
      runtime: _NoopRuntime(),
      fallback: _NoopFallback(),
      options: const OcrPipelineOptions(),
      onMetrics: logOcrMetrics,
    );
    // A missing file makes recognize() take the error path, which reports fallback=true.
    await recognizer.recognize('no-such-dir/no-such-image.jpg');
    final metricLines = printed
        .where((l) => l.startsWith('[VietOcrMetrics]'))
        .toList();
    expect(metricLines, hasLength(1));
    expect(metricLines.single, contains('fallback=true'));
    expect(metricLines.single, contains('err='));
  });

  test('the production dependencies pass OcrPipelineOptions.fromEnvironment() and logOcrMetrics to the recognizer', () {
    // Source-level wiring check: if the factory stops passing these, the
    // --dart-define=OCR_MAX_LINE_ASPECT=0 switch and the metrics line silently stop working.
    final source = File('lib/app/handwriting_ocr_dependencies.dart')
        .readAsStringSync();
    expect(
      source,
      contains('options ?? OcrPipelineOptions.fromEnvironment(),'),
    );
    expect(source, contains('onMetrics: logOcrMetrics,'));
    expect(source, contains('buildVietOcrRecognizer('));
  });

  test('main() builds its dependencies through HandwritingOcrDependencies.production()', () {
    final source = File('lib/main.dart').readAsStringSync();
    expect(source, contains('HandwritingOcrDependencies.production()'));
  });
}

/// Records every debugPrint message until the test ends.
List<String> _captureDebugPrint() {
  final printed = <String>[];
  final previous = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    printed.add(message ?? '');
  };
  addTearDown(() => debugPrint = previous);
  return printed;
}

OcrTimingSnapshot _snapshot({
  required int totalMs,
  required bool usedFallback,
}) {
  return OcrTimingSnapshot(
    preprocessMs: 1,
    detectMs: 2,
    boxExtractMs: 3,
    encodeMs: 4,
    decodeMs: 5,
    recognizeTotalMs: 6,
    totalMs: totalMs,
    lineCount: 1,
    totalDecodeSteps: 7,
    usedFallback: usedFallback,
  );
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
