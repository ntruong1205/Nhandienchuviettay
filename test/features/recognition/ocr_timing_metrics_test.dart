import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nhandienchuviettay/features/recognition/data/ocr_timing_metrics.dart';
import 'package:nhandienchuviettay/features/recognition/data/vietocr_onnx_engine.dart';
import 'package:nhandienchuviettay/features/recognition/data/vietocr_photo_text_recognizer.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';

void main() {
  Uint8List makePng(int w, int h) {
    final canvas = img.Image(width: w, height: h);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    return Uint8List.fromList(img.encodePng(canvas));
  }

  test(
    'Emits detailed stage timings and total decode steps across lines',
    () async {
      OcrTimingSnapshot? captured;
      final runtime = _FakeDetailedRuntime(
        detHandler: (h, w) {
          final map = Float32List(h * w);
          for (var y = 20; y < 36; y++) {
            for (var x = 20; x < 100; x++) {
              map[y * w + x] = 0.9;
            }
          }
          return map;
        },
        lineDetails: const [
          LineRecognitionDetails(
            text: 'tiếng Việt',
            decodeSteps: 11,
            encodeMs: 14,
            decodeMs: 28,
          ),
        ],
      );
      final recognizer = VietOcrPhotoTextRecognizer(
        runtime: runtime,
        readFileBytes: (_) async => makePng(160, 120),
        useIsolate: false,
        onMetrics: (m) => captured = m,
      );

      final text = await recognizer.recognize('page.png');
      expect(text, 'tiếng Việt');
      expect(captured, isNotNull);
      expect(captured!.usedFallback, isFalse);
      expect(captured!.lineCount, 1);
      expect(captured!.totalDecodeSteps, 11);
      expect(captured!.encodeMs, 14);
      expect(captured!.decodeMs, 28);
      expect(captured!.toLogLine(), contains('lines=1'));
      expect(captured!.toLogLine(), contains('steps=11'));
    },
  );

  test(
    'Reports usedFallback=true and survives throwing onMetrics callback',
    () async {
      // Review Focus #5
      OcrTimingSnapshot? captured;
      final recognizer = VietOcrPhotoTextRecognizer(
        runtime: _ThrowingRuntime(),
        fallback: _StubFallback('mlkit text'),
        readFileBytes: (_) async => makePng(160, 120),
        useIsolate: false,
        onMetrics: (m) {
          captured = m;
          throw StateError('logger failure must not crash OCR');
        },
      );

      final text = await recognizer.recognize('page.png');
      expect(text, 'mlkit text');
      expect(captured, isNotNull);
      expect(captured!.usedFallback, isTrue);
      expect(captured!.errorMessage, contains('boom'));
    },
  );
}

final class _FakeDetailedRuntime implements DetailedVietOcrOnnxRuntime {
  _FakeDetailedRuntime({required this.detHandler, required this.lineDetails});

  final Float32List Function(int height, int width) detHandler;
  final List<LineRecognitionDetails> lineDetails;
  int _callIdx = 0;

  @override
  Future<Float32List> runDetector(
    Float32List input,
    int height,
    int width,
  ) async {
    return detHandler(height, width);
  }

  @override
  Future<String> recognizeLine(Float32List lineTensor, int width) async {
    final details = await recognizeLineDetailed(lineTensor, width);
    return details.text;
  }

  @override
  Future<LineRecognitionDetails> recognizeLineDetailed(
    Float32List lineTensor,
    int width,
  ) async {
    return lineDetails[_callIdx++];
  }

  @override
  Future<void> dispose() async {}
}

final class _ThrowingRuntime implements VietOcrOnnxRuntime {
  @override
  Future<Float32List> runDetector(
    Float32List input,
    int height,
    int width,
  ) async {
    throw StateError('boom');
  }

  @override
  Future<String> recognizeLine(Float32List lineTensor, int width) async => '';

  @override
  Future<void> dispose() async {}
}

final class _StubFallback implements PhotoTextRecognizer {
  _StubFallback(this.result);
  final String result;

  @override
  Future<String> recognize(String imagePath) async => result;
}
