import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nhandienchuviettay/features/recognition/data/ocr_pipeline_options.dart';
import 'package:nhandienchuviettay/features/recognition/data/vietocr_onnx_engine.dart';
import 'package:nhandienchuviettay/features/recognition/data/vietocr_photo_text_recognizer.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';

Uint8List makeStripedPng() {
  final canvas = img.Image(width: 960, height: 96);
  img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
  // Vertical 2px strokes every 6px, with a 60px blank gap at x = 450..509.
  for (var x = 20; x < 940; x++) {
    if (x % 6 >= 2 || (x >= 450 && x < 510)) {
      continue;
    }
    for (var y = 30; y < 60; y++) {
      canvas.setPixel(x, y, img.ColorRgb8(0, 0, 0));
    }
  }
  return Uint8List.fromList(img.encodePng(canvas));
}

void main() {
  Uint8List makeBlankPng(int w, int h) {
    final canvas = img.Image(width: w, height: h);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    return Uint8List.fromList(img.encodePng(canvas));
  }

  test('Returns empty string without invoking fallback when detector finds no lines', () async {
    final fallback = _StubFallbackRecognizer('ML Kit should not run');
    final runtime = _FakeVietOcrRuntime(
      detHandler: (h, w) => Float32List(h * w),
      recHandler: (_) => 'ignored',
    );
    final recognizer = VietOcrPhotoTextRecognizer(
      runtime: runtime,
      fallback: fallback,
      readFileBytes: (_) async => makeBlankPng(160, 120),
      useIsolate: false,
    );

    final text = await recognizer.recognize('blank.png');
    expect(text, isEmpty);
    expect(fallback.calls, 0);
    expect(runtime.recCalls, 0);
  });

  test('Recognizes multiple detected lines in top-to-bottom order', () async {
    final fallback = _StubFallbackRecognizer('fallback');
    final runtime = _FakeVietOcrRuntime(
      detHandler: (h, w) {
        final map = Float32List(h * w);
        // Line 1 blob at y=16..32
        for (var y = 16; y < 32; y++) {
          for (var x = 20; x < 100; x++) {
            map[y * w + x] = 0.9;
          }
        }
        // Line 2 blob at y=70..86
        for (var y = 70; y < 86; y++) {
          for (var x = 20; x < 110; x++) {
            map[y * w + x] = 0.9;
          }
        }
        return map;
      },
      recHandler: (callIndex) =>
          callIndex == 0 ? 'hôm nay' : 'tôi đi học ở trường',
    );
    final recognizer = VietOcrPhotoTextRecognizer(
      runtime: runtime,
      fallback: fallback,
      readFileBytes: (_) async => makeBlankPng(160, 120),
      useIsolate: false,
    );

    final text = await recognizer.recognize('page.png');
    expect(text, 'hôm nay\ntôi đi học ở trường');
    expect(runtime.recCalls, 2);
    expect(fallback.calls, 0);
  });

  test(
    'Splits a wide detected line into two recognizer calls joined by one space',
    () async {
      final runtime = _FakeVietOcrRuntime(
        detHandler: (h, w) {
          final map = Float32List(h * w);
          for (var y = 30; y < 60; y++) {
            for (var x = 20; x < 940; x++) {
              map[y * w + x] = 0.9;
            }
          }
          return map;
        },
        recHandler: (callIndex) => callIndex == 0 ? 'hôm nay' : 'trời mưa',
      );
      final recognizer = VietOcrPhotoTextRecognizer(
        runtime: runtime,
        readFileBytes: (_) async => makeStripedPng(),
        useIsolate: false,
        options: const OcrPipelineOptions(maxLineAspect: 16),
      );

      final text = await recognizer.recognize('wide.png');
      expect(runtime.recCalls, 2);
      expect(text, 'hôm nay trời mưa');
    },
  );

  test(
    'Explicit maxLineAspect 0 disables splitting of the same wide line',
    () async {
      final runtime = _FakeVietOcrRuntime(
        detHandler: (h, w) {
          final map = Float32List(h * w);
          for (var y = 30; y < 60; y++) {
            for (var x = 20; x < 940; x++) {
              map[y * w + x] = 0.9;
            }
          }
          return map;
        },
        recHandler: (callIndex) => 'hôm nay trời mưa',
      );
      final recognizer = VietOcrPhotoTextRecognizer(
        runtime: runtime,
        readFileBytes: (_) async => makeStripedPng(),
        useIsolate: false,
        options: const OcrPipelineOptions(maxLineAspect: 0),
      );

      final text = await recognizer.recognize('wide.png');
      expect(runtime.recCalls, 1);
      expect(text, 'hôm nay trời mưa');
    },
  );

  test('Falls back to ML Kit recognizer when ONNX runtime throws', () async {
    final fallback = _StubFallbackRecognizer('văn bản fallback');
    final runtime = _FakeVietOcrRuntime(
      detHandler: (_, _) => throw StateError('ONNX detector unavailable'),
      recHandler: (_) => '',
    );
    final recognizer = VietOcrPhotoTextRecognizer(
      runtime: runtime,
      fallback: fallback,
      readFileBytes: (_) async => makeBlankPng(160, 120),
      useIsolate: false,
    );

    final text = await recognizer.recognize('page.png');
    expect(text, 'văn bản fallback');
    expect(fallback.calls, 1);
  });
}

final class _FakeVietOcrRuntime implements VietOcrOnnxRuntime {
  _FakeVietOcrRuntime({required this.detHandler, required this.recHandler});

  final Float32List Function(int height, int width) detHandler;
  final String Function(int callIndex) recHandler;
  int recCalls = 0;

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
    return recHandler(recCalls++);
  }

  @override
  Future<void> dispose() async {}
}

final class _StubFallbackRecognizer implements PhotoTextRecognizer {
  _StubFallbackRecognizer(this.result);
  final String result;
  int calls = 0;

  @override
  Future<String> recognize(String imagePath) async {
    calls++;
    return result;
  }
}
