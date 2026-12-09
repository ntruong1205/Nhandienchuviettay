import 'dart:typed_data';

// Project-wide Flutter material-package deprecation, also reported in the other tests; suppressed here so the analyze baseline stays 16.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/handwriting_ocr.dart';

import 'features/translation/fake_text_translator.dart';

void main() {
  testWidgets('HandwritingOcrPage embeds in a host MaterialApp with fakes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HandwritingOcrPage(
          photos: const _FakePhotoSource(),
          recognizer: _FakeRecognizer(),
          corrector: const _FakeCorrector(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chụp ảnh chữ viết tay'), findsOneWidget);
    expect(find.byType(HandwritingOcrPage), findsOneWidget);
  });

  test(
    'HandwritingOcrDependencies builds from fakes without touching ONNX',
    () {
      final photos = _FakePhotoSource();
      final recognizer = _FakeRecognizer();
      final corrector = _FakeCorrector();
      final deps = HandwritingOcrDependencies(
        photos: photos,
        recognizer: recognizer,
        corrector: corrector,
      );

      expect(deps.photos, same(photos));
      expect(deps.recognizer, same(recognizer));
      expect(deps.corrector, same(corrector));
    },
  );

  test('HandwritingOcrDependencies is const without a translator and keeps a given one', () {
    const photos = _FakePhotoSource();
    const recognizer = _FakeRecognizer();
    const corrector = _FakeCorrector();
    const withoutTranslator = HandwritingOcrDependencies(
      photos: photos,
      recognizer: recognizer,
      corrector: corrector,
    );
    expect(withoutTranslator.translator, isNull);

    final translator = FakeTextTranslator();
    final withTranslator = HandwritingOcrDependencies(
      photos: photos,
      recognizer: recognizer,
      corrector: corrector,
      translator: translator,
    );
    expect(withTranslator.translator, same(translator));
  });

  test('barrel exports every type a host needs, without deep imports', () {
    // OcrMetricsCallback is a typedef, so it is checked through the typed
    // local below rather than as a Type literal.
    final exported = <Type>[
      HandwritingOcrPage,
      HandwritingOcrDependencies,
      PhotoSource,
      PhotoTextRecognizer,
      SpellingCorrector,
      SpellingSuggestion,
      OcrPipelineOptions,
      VietOcrPhotoTextRecognizer,
      MlKitPhotoTextRecognizer,
      VietOcrOnnxRuntime,
      OcrTimingSnapshot,
      SerializedPhotoTextRecognizer,
      LiveCameraSource,
      LumaFrame,
    ];
    expect(exported, hasLength(14));

    final VietOcrOnnxRuntime runtime = _FakeOnnxRuntime();
    void sink(OcrTimingSnapshot snapshot) {}
    final OcrMetricsCallback onMetrics = sink;
    final recognizer = VietOcrPhotoTextRecognizer(
      runtime: runtime,
      fallback: _FakeRecognizer(),
      options: const OcrPipelineOptions(),
      onMetrics: onMetrics,
    );
    expect(recognizer.runtime, same(runtime));
    expect(recognizer.onMetrics, same(onMetrics));

    const suggestion = SpellingSuggestion(start: 0, end: 2, replacement: 'Em');
    expect(suggestion.replacement, 'Em');
  });
}

final class _FakePhotoSource implements PhotoSource {
  const _FakePhotoSource();

  @override
  Future<String?> takePhoto() async => null;

  @override
  Future<String?> recoverPhoto() async => null;
}

final class _FakeRecognizer implements PhotoTextRecognizer {
  const _FakeRecognizer();

  @override
  Future<String> recognize(String imagePath) async => '';
}

final class _FakeCorrector implements SpellingCorrector {
  const _FakeCorrector();

  @override
  Future<List<SpellingSuggestion>> suggest(String text) async => const [];
}

final class _FakeOnnxRuntime implements VietOcrOnnxRuntime {
  @override
  Future<Float32List> runDetector(
    Float32List input,
    int height,
    int width,
  ) async => Float32List(0);

  @override
  Future<String> recognizeLine(Float32List lineTensor, int width) async => '';

  @override
  Future<void> dispose() async {}
}
