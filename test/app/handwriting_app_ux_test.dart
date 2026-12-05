import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/handwriting_app.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';
import 'package:nhandienchuviettay/features/spelling/data/hybrid_offline_spelling_corrector.dart';
import 'package:nhandienchuviettay/features/spelling/data/vietnamese_spelling_corrector.dart';
import 'package:nhandienchuviettay/features/spelling/domain/spelling_corrector.dart';

void main() {
  testWidgets(
    'Editor stays editable while realtime spelling check is in flight',
    (tester) async {
      final pending = Completer<List<SpellingSuggestion>>();
      await tester.pumpWidget(
        HandwritingApp(
          photos: const _StubPhotoSource(),
          recognizer: _StubRecognizer(''),
          corrector: _SlowCorrector(pending.future),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Em là học xinh');
      await tester.pump(const Duration(milliseconds: 400));

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.readOnly, isFalse);
      expect(find.text('Đang kiểm tra'), findsOneWidget);

      pending.complete(const []);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Shows inline ActiveSuggestionBar directly below editor without overflow when keyboard is open',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(
        HandwritingApp(
          photos: const _StubPhotoSource(),
          recognizer: _StubRecognizer(''),
          corrector: const VietnameseSpellingCorrector(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Em là học xinh.');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();

      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      controller.selection = const TextSelection.collapsed(offset: 8);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Áp dụng'), findsOneWidget);
      expect(find.text('Bỏ qua'), findsOneWidget);

      final fieldBottom = tester.getBottomLeft(find.byType(TextField)).dy;
      final barTop = tester.getTopLeft(find.text('Áp dụng')).dy;
      expect(barTop, greaterThanOrEqualTo(fieldBottom));
      expect(barTop - fieldBottom, lessThan(80));
    },
  );

  testWidgets(
    'Shows basic fallback status pill when ONNX fails without error dialog',
    (tester) async {
      final fallbackHybrid = HybridOfflineSpellingCorrector.withCustomAi(
        ruleCorrector: const VietnameseSpellingCorrector(),
        aiSuggest: (_, {maxIterations}) async =>
            throw StateError('ONNX unavailable'),
      );

      await tester.pumpWidget(
        HandwritingApp(
          photos: const _StubPhotoSource(),
          recognizer: _StubRecognizer(''),
          corrector: fallbackHybrid,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Em là học xinh.');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();

      expect(find.text('Chế độ cơ bản'), findsOneWidget);
      expect(find.text('học xinh → học sinh'), findsOneWidget);
    },
  );

  testWidgets(
    'Empty OCR shows warning banner with retry button and keeps existing text',
    (tester) async {
      await tester.pumpWidget(
        HandwritingApp(
          photos: const _StubPhotoSource(captured: 'blank.jpg'),
          recognizer: _StubRecognizer('   '),
          corrector: const VietnameseSpellingCorrector(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Văn bản đang sửa.');
      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      await tester.pumpAndSettle();

      expect(
        find.text('Chưa thấy chữ trong ảnh. Hãy chụp rõ hơn.'),
        findsOneWidget,
      );
      expect(find.text('Chụp lại'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Văn bản đang sửa.',
      );
    },
  );
}

final class _StubPhotoSource implements PhotoSource {
  const _StubPhotoSource({this.captured});
  final String? captured;
  @override
  Future<String?> takePhoto() async => captured;
  @override
  Future<String?> recoverPhoto() async => null;
}

final class _StubRecognizer implements PhotoTextRecognizer {
  _StubRecognizer(this.result);
  final String result;
  @override
  Future<String> recognize(String imagePath) async => result;
}

final class _SlowCorrector implements SpellingCorrector {
  _SlowCorrector(this._future);
  final Future<List<SpellingSuggestion>> _future;
  @override
  Future<List<SpellingSuggestion>> suggest(String text) => _future;
}
