// Kiểm thử tích hợp: chạy pipeline VietOCR thật (ONNX qua flutter_onnxruntime)
// trên thiết bị Android. Ảnh đọc qua rootBundle, không qua đường dẫn file.
//
// Chạy: flutter test integration_test -d <emulator id>

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:nhandienchuviettay/features/recognition/data/ocr_pipeline_options.dart';
import 'package:nhandienchuviettay/features/recognition/data/ocr_timing_metrics.dart';
import 'package:nhandienchuviettay/features/recognition/data/vietocr_onnx_engine.dart';
import 'package:nhandienchuviettay/features/recognition/data/vietocr_photo_text_recognizer.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

const _fixtureDir = 'test/fixtures/ocr';
const _blankPath = 'generated/blank_512x256.png';

/// Ngưỡng rộng: chỉ bắt hỏng hóc lớn. Số CER thật lấy từ benchmark desktop.
const _maxCer = 0.5;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FlutterVietOcrOnnxRuntime runtime;
  late VietOcrPhotoTextRecognizer recognizer;
  final metrics = <OcrTimingSnapshot>[];

  setUpAll(() {
    runtime = FlutterVietOcrOnnxRuntime();
    recognizer = VietOcrPhotoTextRecognizer(
      runtime: runtime,
      readFileBytes: _readBytes,
      options: const OcrPipelineOptions(),
      onMetrics: (snapshot) {
        metrics.add(snapshot);
        debugPrint(snapshot.toLogLine());
      },
    );
  });

  tearDownAll(() async {
    await runtime.dispose();
  });

  test(
    'fixtures: recognize returns non-empty text with CER <= $_maxCer',
    () async {
      final fixtures = jsonDecode(
        await rootBundle.loadString('$_fixtureDir/expected.json'),
      ) as List<dynamic>;
      expect(fixtures, isNotEmpty);

      for (final raw in fixtures) {
        final entry = raw as Map<String, dynamic>;
        final id = entry['id'] as String;
        final truth = entry['ground_truth'] as String;
        final path = '$_fixtureDir/${entry['image']}';

        final before = metrics.length;
        final watch = Stopwatch()..start();
        final text = await recognizer.recognize(path);
        watch.stop();

        final cer = computeCer(hypothesis: text, reference: truth);
        debugPrint(
          '[OcrEmulatorFixture] id=$id wall=${watch.elapsedMilliseconds}ms '
          'cer=${(cer * 100).toStringAsFixed(2)}% text="$text"',
        );

        expect(
          text.trim(),
          isNotEmpty,
          reason: 'fixture $id returned empty text',
        );
        expect(
          cer,
          lessThanOrEqualTo(_maxCer),
          reason:
              'fixture $id CER ${cer.toStringAsFixed(3)} > $_maxCer '
              '(got "$text")',
        );

        expect(metrics.length, before + 1, reason: 'fixture $id: no metrics');
        final snapshot = metrics.last;
        expect(
          snapshot.usedFallback,
          isFalse,
          reason: 'fixture $id used fallback',
        );
        expect(
          snapshot.lineCount,
          greaterThan(0),
          reason: 'fixture $id: no lines detected',
        );
        expect(
          snapshot.totalDecodeSteps,
          greaterThan(0),
          reason: 'fixture $id: no decode steps',
        );
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );

  test(
    'computeCer: edits over max(1, reference length), whitespace-insensitive',
    () {
      expect(computeCer(hypothesis: 'abc', reference: 'abc'), 0);
      expect(
        computeCer(hypothesis: 'abd', reference: 'abc'),
        closeTo(1 / 3, 1e-9),
      );
      expect(computeCer(hypothesis: '  a  b ', reference: 'a b'), 0);
      expect(computeCer(hypothesis: '', reference: 'ab'), 1);
      expect(computeCer(hypothesis: 'x', reference: ''), 1);
    },
  );

  test('blank 512x256 white image: recognize returns empty string without throwing', () async {
    final text = await recognizer.recognize(_blankPath);
    expect(text, '');
  }, timeout: const Timeout(Duration(minutes: 5)));
}

/// Đọc ảnh: ảnh trắng sinh trong test, còn lại đọc từ asset qua rootBundle.
Future<Uint8List> _readBytes(String path) async {
  if (path == _blankPath) {
    final canvas = img.Image(width: 512, height: 256);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    return Uint8List.fromList(img.encodePng(canvas));
  }
  final data = await rootBundle.load(path);
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// CER = số phép sửa (Levenshtein theo rune) / max(1, độ dài tham chiếu).
/// Chuẩn hóa: NFC, bỏ khoảng trắng đầu cuối, gộp khoảng trắng liên tiếp.
double computeCer({required String hypothesis, required String reference}) {
  final hyp = _normalize(hypothesis).runes.toList();
  final ref = _normalize(reference).runes.toList();
  final edits = _levenshtein(ref, hyp);
  return edits / math.max(1, ref.length);
}

String _normalize(String text) =>
    unorm.nfc(text).trim().replaceAll(RegExp(r'\s+'), ' ');

int _levenshtein(List<int> a, List<int> b) {
  var prev = List<int>.generate(b.length + 1, (j) => j);
  for (var i = 1; i <= a.length; i++) {
    final curr = List<int>.filled(b.length + 1, 0);
    curr[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      curr[j] = math.min(
        math.min(curr[j - 1] + 1, prev[j] + 1),
        prev[j - 1] + cost,
      );
    }
    prev = curr;
  }
  return prev[b.length];
}
