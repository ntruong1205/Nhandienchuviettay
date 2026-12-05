import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/handwriting_app.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';
import 'package:nhandienchuviettay/features/spelling/data/vietnamese_spelling_corrector.dart';

void main() {
  testWidgets('Reads a camera photo and preserves the original OCR result', (
    tester,
  ) async {
    final recognizer = _FakeRecognizer('Em là học xinh.');
    await tester.pumpWidget(
      HandwritingApp(
        photos: const _FakePhotoSource(capturedPath: 'camera.jpg'),
        recognizer: recognizer,
        corrector: const VietnameseSpellingCorrector(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chụp ảnh chữ viết tay'));
    await tester.pumpAndSettle();

    expect(recognizer.imagePaths, ['camera.jpg']);
    expect(_inputText(tester), 'Em là học xinh.');
    final suggestion = find.text('học xinh → học sinh');
    await tester.ensureVisible(suggestion);
    await tester.tap(suggestion);
    await tester.pumpAndSettle();

    expect(_inputText(tester), 'Em là học sinh.');
    final original = find.text('Văn bản OCR gốc');
    await tester.ensureVisible(original);
    await tester.tap(original);
    await tester.pumpAndSettle();
    expect(find.text('Em là học xinh.'), findsOneWidget);
  });

  testWidgets('Recovers a photo and keeps the result if capture is cancelled', (
    tester,
  ) async {
    final recognizer = _FakeRecognizer('Tiếng Việt.');
    await tester.pumpWidget(
      HandwritingApp(
        photos: const _FakePhotoSource(recoveredPath: 'recovered.jpg'),
        recognizer: recognizer,
        corrector: const VietnameseSpellingCorrector(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chụp ảnh chữ viết tay'));
    await tester.pumpAndSettle();

    expect(recognizer.imagePaths, ['recovered.jpg']);
    expect(_inputText(tester), 'Tiếng Việt.');
  });

  testWidgets('Shows a visible message when the photo has no text', (
    tester,
  ) async {
    await tester.pumpWidget(
      HandwritingApp(
        photos: const _FakePhotoSource(capturedPath: 'blank.jpg'),
        recognizer: _FakeRecognizer('   '),
        corrector: const VietnameseSpellingCorrector(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chụp ảnh chữ viết tay'));
    await tester.pumpAndSettle();

    expect(
      find.text('Chưa thấy chữ trong ảnh. Hãy chụp rõ hơn.'),
      findsOneWidget,
    );
    expect(_inputText(tester), isEmpty);
  });

  testWidgets(
    'Highlights spelling errors in realtime and allows applying or ignoring via inline bar',
    (tester) async {
      await tester.pumpWidget(
        HandwritingApp(
          photos: const _FakePhotoSource(),
          recognizer: _FakeRecognizer(''),
          corrector: const VietnameseSpellingCorrector(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Em là học xinh.');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();

      // Place cursor inside 'học xinh' (offset 8)
      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      controller.selection = const TextSelection.collapsed(offset: 8);
      await tester.pump();

      expect(find.text('Áp dụng'), findsOneWidget);
      expect(find.text('Bỏ qua'), findsOneWidget);

      await tester.tap(find.text('Bỏ qua'));
      await tester.pumpAndSettle();
      expect(find.text('Áp dụng'), findsNothing);
      expect(_inputText(tester), 'Em là học xinh.');
    },
  );

  testWidgets(
    'Resets ignored words and prior suggestions when scanning a new photo',
    (tester) async {
      final photos = _QueuedPhotoSource(['p1.jpg', 'p2.jpg']);
      final recognizer = _QueuedRecognizer([
        'Em là học xinh.',
        'Bạn là học xinh.',
      ]);
      await tester.pumpWidget(
        HandwritingApp(
          photos: photos,
          recognizer: recognizer,
          corrector: const VietnameseSpellingCorrector(),
        ),
      );
      await tester.pumpAndSettle();

      // Scan photo 1 and ignore 'học xinh'
      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      await tester.pumpAndSettle();
      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      controller.selection = const TextSelection.collapsed(offset: 8);
      await tester.pump();
      await tester.tap(find.text('Bỏ qua'));
      await tester.pumpAndSettle();
      expect(find.text('học xinh → học sinh'), findsNothing);

      // Scan photo 2 -> ignore list from photo 1 must be cleared
      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      await tester.pumpAndSettle();
      expect(_inputText(tester), 'Bạn là học xinh.');
      expect(find.text('học xinh → học sinh'), findsOneWidget);
    },
  );
}

String _inputText(WidgetTester tester) {
  return tester.widget<TextField>(find.byType(TextField)).controller!.text;
}

final class _FakePhotoSource implements PhotoSource {
  const _FakePhotoSource({this.capturedPath, this.recoveredPath});

  final String? capturedPath;
  final String? recoveredPath;

  @override
  Future<String?> takePhoto() async => capturedPath;

  @override
  Future<String?> recoverPhoto() async => recoveredPath;
}

final class _FakeRecognizer implements PhotoTextRecognizer {
  _FakeRecognizer(this.result);

  final String result;
  final imagePaths = <String>[];

  @override
  Future<String> recognize(String imagePath) async {
    imagePaths.add(imagePath);
    return result;
  }
}

final class _QueuedPhotoSource implements PhotoSource {
  _QueuedPhotoSource(this.paths);
  final List<String?> paths;
  int _index = 0;

  @override
  Future<String?> takePhoto() async =>
      _index < paths.length ? paths[_index++] : null;

  @override
  Future<String?> recoverPhoto() async => null;
}

final class _QueuedRecognizer implements PhotoTextRecognizer {
  _QueuedRecognizer(this.results);
  final List<String> results;
  int _index = 0;

  @override
  Future<String> recognize(String imagePath) async =>
      _index < results.length ? results[_index++] : '';
}
