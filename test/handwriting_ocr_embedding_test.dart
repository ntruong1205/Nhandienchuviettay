// Material is deprecated in this SDK; suppressed on this one import so the
// new test file adds no analyzer finding (the page under test is Material).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/spelling/domain/spelling_corrector.dart';
import 'package:nhandienchuviettay/handwriting_ocr.dart';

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
      const deps = HandwritingOcrDependencies(
        photos: _FakePhotoSource(),
        recognizer: _FakeRecognizer(),
        corrector: _FakeCorrector(),
      );

      expect(deps.photos, isA<PhotoSource>());
      expect(deps.recognizer, isA<PhotoTextRecognizer>());
      expect(deps.corrector, isA<SpellingCorrector>());
    },
  );

  test('barrel file exports the embedding surface', () {
    final exported = <Type>[
      HandwritingOcrPage,
      HandwritingOcrDependencies,
      PhotoSource,
      PhotoTextRecognizer,
      SpellingCorrector,
      OcrPipelineOptions,
      VietOcrPhotoTextRecognizer,
      MlKitPhotoTextRecognizer,
    ];
    expect(exported, hasLength(8));
    expect(exported, contains(HandwritingOcrPage));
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
