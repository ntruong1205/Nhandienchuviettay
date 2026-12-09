import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// Lỗi đang báo là deprecation của 'package:flutter/material.dart' (cùng kết quả với các file lib, nằm trong cơ sở 16 cảnh báo của analyze).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nhandienchuviettay/app/handwriting_app.dart';
import 'package:nhandienchuviettay/app/widgets/original_ocr_card.dart';
import 'package:nhandienchuviettay/features/live_ocr/domain/live_camera_source.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';
import 'package:nhandienchuviettay/features/spelling/data/vietnamese_spelling_corrector.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('ocr_photo_card_test_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  /// Ghi một ảnh PNG hợp lệ nhỏ vào thư mục tạm và trả về đường dẫn.
  String writePng(String name) {
    final pixels = img.Image(width: 2, height: 2);
    final file = File('${tempDir.path}${Platform.pathSeparator}$name')
      ..writeAsBytesSync(img.encodePng(pixels));
    return file.path;
  }

  group('OriginalOcrCard without a photo', () {
    testWidgets('renders the text with no thumbnail, as before', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OriginalOcrCard(originalText: 'Em là học xinh.'),
          ),
        ),
      );

      expect(find.byKey(const Key('ocr-photo-thumbnail')), findsNothing);
      expect(find.byType(Image), findsNothing);
      final tile = tester.widget<ExpansionTile>(find.byType(ExpansionTile));
      expect(tile.leading, isNull);

      await tester.tap(find.text('Văn bản OCR gốc'));
      await tester.pumpAndSettle();
      expect(_recognizedText('Em là học xinh.'), findsOneWidget);
    });
  });

  group('Photo capture result', () {
    testWidgets(
      'a capture shows the photo thumbnail beside the recognized text',
      (tester) async {
        final png = writePng('captured.png');
        await tester.pumpWidget(
          _page(
            photos: _QueuedPhotoSource([png]),
            recognizer: _FakeRecognizer('Em là học xinh.'),
          ),
        );
        await tester.pumpAndSettle();

        await _capture(tester);

        expect(_inputText(tester), 'Em là học xinh.');
        final thumbnail = find.byKey(const Key('ocr-photo-thumbnail'));
        expect(thumbnail, findsOneWidget);
        expect(
          find.descendant(of: thumbnail, matching: find.byType(Image)),
          findsOneWidget,
        );
        expect(_thumbnailPath(tester), png);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'a screen reader can activate the thumbnail (tap action) to enlarge it',
      (tester) async {
        final png = writePng('sr.png');
        await tester.pumpWidget(
          _page(
            photos: _QueuedPhotoSource([png]),
            recognizer: _FakeRecognizer('Em là học xinh.'),
          ),
        );
        await tester.pumpAndSettle();
        await _capture(tester);

        final semantics = tester.ensureSemantics();
        try {
          // Nhãn khớp đúng từng ký tự: container: true tách nút ảnh khỏi tiêu đề thẻ.
          final node = tester.getSemantics(
            find.bySemanticsLabel('Ảnh vừa chụp, chạm để phóng to'),
          );
          expect(
            node,
            matchesSemantics(
              label: 'Ảnh vừa chụp, chạm để phóng to',
              isButton: true,
              hasTapAction: true,
            ),
          );
          node.owner!.performAction(node.id, SemanticsAction.tap);
          await tester.pumpAndSettle();
          expect(find.byType(InteractiveViewer), findsOneWidget);
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets(
      'tapping the thumbnail does not toggle the tile; the arrow still does',
      (tester) async {
        final png = writePng('tile.png');
        await tester.pumpWidget(
          _page(
            photos: _QueuedPhotoSource([png]),
            recognizer: _FakeRecognizer('Em là học xinh.'),
          ),
        );
        await tester.pumpAndSettle();
        await _capture(tester);
        expect(_tileExpanded(tester), isFalse);

        await tester.tap(find.byKey(const Key('ocr-photo-thumbnail')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đóng'));
        await tester.pumpAndSettle();
        expect(_tileExpanded(tester), isFalse);

        await tester.tap(find.byIcon(Icons.expand_more));
        await tester.pumpAndSettle();
        expect(_tileExpanded(tester), isTrue);
      },
    );

    testWidgets(
      'a recognizer exception during a new capture keeps the previous text and photo',
      (tester) async {
        final first = writePng('kept.png');
        final second = writePng('failed.png');
        await tester.pumpWidget(
          _page(
            photos: _QueuedPhotoSource([first, second]),
            recognizer: _FailingSecondRecognizer('Em là học xinh.'),
          ),
        );
        await tester.pumpAndSettle();
        await _capture(tester);

        await _capture(tester);

        expect(
          find.text('Không nhận diện được ảnh. Hãy thử chụp lại.'),
          findsOneWidget,
        );
        expect(_inputText(tester), 'Em là học xinh.');
        expect(_thumbnailPath(tester), first);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a live-mode result shows no thumbnail', (tester) async {
      final cameras = <_FakeLiveCamera>[];
      await tester.pumpWidget(
        _page(
          photos: _QueuedPhotoSource(const []),
          recognizer: _FakeRecognizer('Em là học xinh.'),
          liveCameraFactory: () {
            final camera = _FakeLiveCamera();
            cameras.add(camera);
            return camera;
          },
        ),
      );
      await tester.pumpAndSettle();

      await _liveScan(tester, cameras, 'Em là học xinh.');

      expect(_inputText(tester), 'Em là học xinh.');
      expect(find.byKey(const Key('ocr-photo-thumbnail')), findsNothing);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a live result after a capture removes the thumbnail', (
      tester,
    ) async {
      final png = writePng('first.png');
      final recognizer = _FakeRecognizer('Em là học xinh.');
      final cameras = <_FakeLiveCamera>[];
      await tester.pumpWidget(
        _page(
          photos: _QueuedPhotoSource([png]),
          recognizer: recognizer,
          liveCameraFactory: () {
            final camera = _FakeLiveCamera();
            cameras.add(camera);
            return camera;
          },
        ),
      );
      await tester.pumpAndSettle();
      await _capture(tester);
      expect(find.byKey(const Key('ocr-photo-thumbnail')), findsOneWidget);

      recognizer.result = 'Bạn là học sinh.';
      await _liveScan(tester, cameras, 'Bạn là học sinh.');

      expect(_inputText(tester), 'Bạn là học sinh.');
      expect(find.byKey(const Key('ocr-photo-thumbnail')), findsNothing);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets(
      'a missing photo file still shows the text and an error icon without throwing',
      (tester) async {
        final missing = '${tempDir.path}${Platform.pathSeparator}missing.png';
        await tester.pumpWidget(
          _page(
            photos: _QueuedPhotoSource([missing]),
            recognizer: _FakeRecognizer('Em là học xinh.'),
          ),
        );
        await tester.pumpAndSettle();

        await _capture(tester);
        await _pumpUntilFound(tester, find.byIcon(Icons.broken_image_outlined));

        expect(_inputText(tester), 'Em là học xinh.');
        expect(find.byKey(const Key('ocr-photo-thumbnail')), findsOneWidget);
        expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('tapping the thumbnail opens a zoomable photo dialog', (
      tester,
    ) async {
      final png = writePng('zoom.png');
      await tester.pumpWidget(
        _page(
          photos: _QueuedPhotoSource([png]),
          recognizer: _FakeRecognizer('Em là học xinh.'),
        ),
      );
      await tester.pumpAndSettle();
      await _capture(tester);

      await tester.tap(find.byKey(const Key('ocr-photo-thumbnail')));
      await tester.pumpAndSettle();

      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('Đóng'), findsOneWidget);

      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();

      expect(find.byType(InteractiveViewer), findsNothing);
      expect(find.byKey(const Key('ocr-photo-thumbnail')), findsOneWidget);
    });

    testWidgets(
      'a cancelled capture or a blank result keeps the previous text and photo',
      (tester) async {
        final first = writePng('first.png');
        final second = writePng('second.png');
        await tester.pumpWidget(
          _page(
            // Lượt thứ hai trả về '   ' (không có chữ), lượt thứ ba là null (hủy).
            photos: _QueuedPhotoSource([first, second, null]),
            recognizer: _QueuedRecognizer(['Em là học xinh.', '   ']),
          ),
        );
        await tester.pumpAndSettle();
        await _capture(tester);

        await _capture(tester);
        expect(
          find.text('Chưa thấy chữ trong ảnh. Hãy chụp rõ hơn.'),
          findsOneWidget,
        );
        expect(_thumbnailPath(tester), first);

        await _capture(tester);
        expect(_inputText(tester), 'Em là học xinh.');
        expect(_thumbnailPath(tester), first);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

/// Thẻ đang mở hay thu gọn: ExpansionTile chỉ dựng nội dung khi đã mở (chưa thu hẳn).
bool _tileExpanded(WidgetTester tester) =>
    find.byType(SelectableText).evaluate().isNotEmpty;

String _inputText(WidgetTester tester) {
  return tester.widget<TextField>(find.byType(TextField)).controller!.text;
}

/// Đường dẫn ảnh của thẻ kết quả (Image.file bọc FileImage trong ResizeImage khi có cacheWidth).
String _thumbnailPath(WidgetTester tester) {
  final image = tester.widget<Image>(
    find.descendant(
      of: find.byKey(const Key('ocr-photo-thumbnail')),
      matching: find.byType(Image),
    ),
  );
  final provider = image.image;
  final file = provider is ResizeImage ? provider.imageProvider : provider;
  return (file as FileImage).file.path;
}

/// Bấm nút camera rồi chọn "Chụp ảnh" trong bảng chọn.
Future<void> _capture(WidgetTester tester) async {
  await tester.tap(find.text('Chụp ảnh chữ viết tay'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, 'Chụp ảnh'));
  await tester.pumpAndSettle();
}

/// Chạy một lượt quét trực tiếp đến khi nhận được [text] và bấm "Dùng văn bản này".
Future<void> _liveScan(
  WidgetTester tester,
  List<_FakeLiveCamera> cameras,
  String text,
) async {
  await tester.tap(find.text('Chụp ảnh chữ viết tay'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, 'Quét trực tiếp'));
  await tester.pumpAndSettle();
  for (var i = 0; i < 4; i++) {
    cameras.last.push(100);
    await _settle(tester);
  }
  await tester.tap(find.widgetWithText(FilledButton, 'Dùng văn bản này'));
  await _flush(tester);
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

/// Đọc IO thật của Image.file đến khi [finder] xuất hiện, tối đa 200 vòng (không chờ theo thời gian cố định).
Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 200 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
}

Finder _recognizedText(String text) => find.byWidgetPredicate(
  (widget) => widget is SelectableText && widget.data == text,
);

Widget _page({
  required PhotoSource photos,
  required PhotoTextRecognizer recognizer,
  LiveCameraSource Function()? liveCameraFactory,
}) {
  return MaterialApp(
    home: HandwritingOcrPage(
      photos: photos,
      recognizer: recognizer,
      corrector: const VietnameseSpellingCorrector(),
      liveCameraFactory: liveCameraFactory,
    ),
  );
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

final class _FakeRecognizer implements PhotoTextRecognizer {
  _FakeRecognizer(this.result);

  String result;

  @override
  Future<String> recognize(String imagePath) async => result;
}

final class _QueuedRecognizer implements PhotoTextRecognizer {
  _QueuedRecognizer(this.results);

  final List<String> results;
  int _index = 0;

  @override
  Future<String> recognize(String imagePath) async =>
      _index < results.length ? results[_index++] : '';
}

/// Camera giả cho màn quét trực tiếp: đẩy khung độ sáng bằng tay.
/// Lượt đầu trả về [text]; từ lượt sau ném lỗi như một bộ nhận dạng hỏng.
final class _FailingSecondRecognizer implements PhotoTextRecognizer {
  _FailingSecondRecognizer(this.text);

  final String text;
  int _calls = 0;

  @override
  Future<String> recognize(String imagePath) async {
    _calls++;
    if (_calls > 1) {
      throw StateError('OCR engine failed');
    }
    return text;
  }
}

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
  Future<void> dispose() => _frames.close();
}
