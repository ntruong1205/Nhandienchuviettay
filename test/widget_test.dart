import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/handwriting_app.dart';
import 'package:nhandienchuviettay/features/live_ocr/domain/live_camera_source.dart';
import 'package:nhandienchuviettay/features/live_ocr/presentation/live_scan_page.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';
import 'package:nhandienchuviettay/features/spelling/data/vietnamese_spelling_corrector.dart';
import 'package:nhandienchuviettay/features/spelling/domain/spelling_corrector.dart';

void main() {
  testWidgets(
    'Camera button opens a chooser with live scan and photo capture',
    (tester) async {
      final photos = _CountingPhotoSource('camera.jpg');
      await tester.pumpWidget(
        _page(
          photos: photos,
          recognizer: _FakeRecognizer('Em là học xinh.'),
          corrector: const VietnameseSpellingCorrector(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ListTile, 'Chụp ảnh'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Quét trực tiếp'), findsOneWidget);
      expect(photos.takeCount, 0);
    },
  );

  testWidgets('Choosing "Chụp ảnh" in the chooser takes one photo', (
    tester,
  ) async {
    final photos = _CountingPhotoSource('camera.jpg');
    final recognizer = _FakeRecognizer('Em là học xinh.');
    await tester.pumpWidget(
      _page(
        photos: photos,
        recognizer: recognizer,
        corrector: const VietnameseSpellingCorrector(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chụp ảnh chữ viết tay'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Chụp ảnh'));
    await tester.pumpAndSettle();

    expect(photos.takeCount, 1);
    expect(recognizer.imagePaths, ['camera.jpg']);
    expect(_inputText(tester), 'Em là học xinh.');
  });

  testWidgets(
    'Choosing "Quét trực tiếp" opens the live page; "Dùng văn bản này" fills the editor and starts spelling',
    (tester) async {
      final photos = _CountingPhotoSource('unused.jpg');
      final recognizer = _FakeRecognizer('Em là học xinh.');
      final corrector = _RecordingCorrector();
      final cameras = <_FakeLiveCamera>[];
      await tester.pumpWidget(
        _page(
          photos: photos,
          recognizer: recognizer,
          corrector: corrector,
          liveCameraFactory: () {
            final camera = _FakeLiveCamera();
            cameras.add(camera);
            return camera;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Quét trực tiếp'));
      await tester.pumpAndSettle();

      expect(find.byType(LiveScanPage), findsOneWidget);
      expect(photos.takeCount, 0);

      await tester.tap(find.widgetWithText(FilledButton, 'Bắt đầu quét'));
      await tester.pump();
      await _pushStill(tester, cameras.single, 100, 4);
      expect(_recognizedText('Em là học xinh.'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Dùng văn bản này'));
      await _flush(tester);

      expect(find.byType(LiveScanPage), findsNothing);
      expect(_inputText(tester), 'Em là học xinh.');
      expect(corrector.inputs, contains('Em là học xinh.'));
      expect(find.text('học xinh → học sinh'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Dismissing the chooser without a choice does nothing', (
    tester,
  ) async {
    final photos = _CountingPhotoSource('camera.jpg');
    final recognizer = _FakeRecognizer('Em là học xinh.');
    await tester.pumpWidget(
      _page(
        photos: photos,
        recognizer: recognizer,
        corrector: const VietnameseSpellingCorrector(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chụp ảnh chữ viết tay'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(photos.takeCount, 0);
    expect(recognizer.imagePaths, isEmpty);
    expect(_inputText(tester), isEmpty);
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(LiveScanPage), findsNothing);
  });

  testWidgets(
    'while OCR is busy the camera button is disabled, so tapping it opens no chooser',
    (tester) async {
      final pending = Completer<String>();
      final photos = _CountingPhotoSource('camera.jpg');
      await tester.pumpWidget(
        _page(
          photos: photos,
          recognizer: _PendingRecognizer(pending.future),
          corrector: const VietnameseSpellingCorrector(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Chụp ảnh'));
      // Chờ hết hoạt ảnh đóng bảng; không dùng pumpAndSettle vì thanh tiến trình chạy mãi.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // OCR is still pending: the camera button is disabled and no chooser opens.
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Chụp ảnh chữ viết tay'),
      );
      expect(button.onPressed, isNull);
      // The "Chụp lại" banner is cleared when a scan starts, so it is not shown while busy.
      expect(find.text('Chụp lại'), findsNothing);
      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      await tester.pump();
      expect(find.widgetWithText(ListTile, 'Quét trực tiếp'), findsNothing);
      expect(photos.takeCount, 1);

      pending.complete('Em là học xinh.');
      await tester.pumpAndSettle();
      expect(_inputText(tester), 'Em là học xinh.');
    },
  );

  testWidgets(
    'a photo recovered at launch goes straight to OCR without the chooser',
    (tester) async {
      final photos = _CountingPhotoSource(
        'camera.jpg',
        recoveredPath: 'recovered.jpg',
      );
      final recognizer = _FakeRecognizer('Em là học xinh.');
      await tester.pumpWidget(
        _page(
          photos: photos,
          recognizer: recognizer,
          corrector: const VietnameseSpellingCorrector(),
        ),
      );
      await tester.pumpAndSettle();

      expect(recognizer.imagePaths, ['recovered.jpg']);
      expect(_inputText(tester), 'Em là học xinh.');
      expect(photos.takeCount, 0);
      expect(find.text('Quét trực tiếp'), findsNothing);
    },
  );

  testWidgets('The "Chụp lại" retry on a blank OCR result opens the chooser', (
    tester,
  ) async {
    await tester.pumpWidget(
      _page(
        photos: _CountingPhotoSource('blank.jpg'),
        recognizer: _FakeRecognizer('   '),
        corrector: const VietnameseSpellingCorrector(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chụp ảnh chữ viết tay'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Chụp ảnh'));
    await tester.pumpAndSettle();
    expect(
      find.text('Chưa thấy chữ trong ảnh. Hãy chụp rõ hơn.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Chụp lại'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ListTile, 'Quét trực tiếp'), findsOneWidget);
  });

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

    await _tapCapture(tester);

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

    await _tapCapture(tester);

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

    await _tapCapture(tester);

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
      await _tapCapture(tester);
      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      controller.selection = const TextSelection.collapsed(offset: 8);
      await tester.pump();
      await tester.tap(find.text('Bỏ qua'));
      await tester.pumpAndSettle();
      expect(find.text('học xinh → học sinh'), findsNothing);

      // Scan photo 2 -> ignore list from photo 1 must be cleared
      await _tapCapture(tester);
      expect(_inputText(tester), 'Bạn là học xinh.');
      expect(find.text('học xinh → học sinh'), findsOneWidget);
    },
  );

  testWidgets(
    'a capture after leaving live scan waits for the live recognize still running, never overlapping it',
    (tester) async {
      final liveResult = Completer<String>();
      final recognizer = _ProbeRecognizer(
        (path) => path == 'live.jpg'
            ? liveResult.future
            : Future<String>.value('Bạn là học xinh.'),
      );
      final cameras = <_FakeLiveCamera>[];
      await tester.pumpWidget(
        _page(
          photos: _CountingPhotoSource('camera.jpg'),
          recognizer: recognizer,
          corrector: const VietnameseSpellingCorrector(),
          liveCameraFactory: () {
            final camera = _FakeLiveCamera();
            cameras.add(camera);
            return camera;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Quét trực tiếp'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Bắt đầu quét'));
      await tester.pump();
      await _pushStill(tester, cameras.single, 100, 4);
      expect(recognizer.started, ['live.jpg']);

      // Rời màn quét khi nhận dạng trực tiếp vẫn đang chạy.
      await tester.tap(find.byTooltip('Quay lại'));
      await _flush(tester);
      expect(find.byType(LiveScanPage), findsNothing);

      // Chụp ảnh ngay sau đó: phải chờ lần trực tiếp xong, không chạy song song.
      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.widgetWithText(ListTile, 'Chụp ảnh'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await _settle(tester);
      await _settle(tester);
      expect(recognizer.started, ['live.jpg']);
      expect(recognizer.maxActive, 1);

      liveResult.complete('Em là học xinh.');
      await _flush(tester);

      expect(recognizer.started, ['live.jpg', 'camera.jpg']);
      expect(recognizer.maxActive, 1);
      expect(_inputText(tester), 'Bạn là học xinh.');
      expect(tester.takeException(), isNull);
    },
  );
}

String _inputText(WidgetTester tester) {
  return tester.widget<TextField>(find.byType(TextField)).controller!.text;
}

/// Bấm nút camera rồi chọn "Chụp ảnh" trong bảng chọn.
Future<void> _tapCapture(WidgetTester tester) async {
  await tester.tap(find.text('Chụp ảnh chữ viết tay'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, 'Chụp ảnh'));
  await tester.pumpAndSettle();
}

Widget _page({
  required PhotoSource photos,
  required PhotoTextRecognizer recognizer,
  required SpellingCorrector corrector,
  LiveCameraSource Function()? liveCameraFactory,
}) {
  return MaterialApp(
    home: HandwritingOcrPage(
      photos: photos,
      recognizer: recognizer,
      corrector: corrector,
      liveCameraFactory: liveCameraFactory,
    ),
  );
}

/// Nhường một vòng event loop thật rồi dựng lại khung hình (xem live_scan_page_test).
Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}

Future<void> _flush(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

Future<void> _pushStill(
  WidgetTester tester,
  _FakeLiveCamera camera,
  int value,
  int count,
) async {
  for (var i = 0; i < count; i++) {
    camera.push(value);
    await _settle(tester);
  }
}

Finder _recognizedText(String text) => find.byWidgetPredicate(
  (widget) => widget is SelectableText && widget.data == text,
);

final class _CountingPhotoSource implements PhotoSource {
  _CountingPhotoSource(this.capturedPath, {this.recoveredPath});

  final String? capturedPath;
  final String? recoveredPath;
  int takeCount = 0;

  @override
  Future<String?> takePhoto() async {
    takeCount++;
    return capturedPath;
  }

  @override
  Future<String?> recoverPhoto() async => recoveredPath;
}

/// Bộ sửa chính tả thật, ghi lại các văn bản được kiểm tra.
final class _RecordingCorrector implements SpellingCorrector {
  final List<String> inputs = [];
  static const _inner = VietnameseSpellingCorrector();

  @override
  Future<List<SpellingSuggestion>> suggest(String text) {
    inputs.add(text);
    return _inner.suggest(text);
  }
}

/// Nhận dạng chưa xong cho tới khi [result] hoàn tất.
final class _PendingRecognizer implements PhotoTextRecognizer {
  _PendingRecognizer(this.result);

  final Future<String> result;

  @override
  Future<String> recognize(String imagePath) => result;
}

/// Camera giả cho màn quét trực tiếp: đẩy khung độ sáng bằng tay.
final class _FakeLiveCamera implements LiveCameraSource {
  final StreamController<LumaFrame> _frames =
      StreamController<LumaFrame>.broadcast();

  @override
  Stream<LumaFrame> get frames => _frames.stream;

  void push(int value) => _frames.add(
    LumaFrame(Uint8List.fromList(List<int>.filled(lumaFrameLength, value))),
  );

  @override
  Future<String> capture() async => 'live.jpg';

  @override
  Future<void> dispose() async {}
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

/// Nhận dạng giả đếm số lần chạy đồng thời; [respond] quyết định kết quả từng ảnh.
final class _ProbeRecognizer implements PhotoTextRecognizer {
  _ProbeRecognizer(this.respond);

  final Future<String> Function(String path) respond;
  final List<String> started = [];
  int maxActive = 0;
  int _active = 0;

  @override
  Future<String> recognize(String imagePath) async {
    started.add(imagePath);
    _active++;
    if (_active > maxActive) maxActive = _active;
    try {
      return await respond(imagePath);
    } finally {
      _active--;
    }
  }
}

final class _QueuedRecognizer implements PhotoTextRecognizer {
  _QueuedRecognizer(this.results);
  final List<String> results;
  int _index = 0;

  @override
  Future<String> recognize(String imagePath) async =>
      _index < results.length ? results[_index++] : '';
}
