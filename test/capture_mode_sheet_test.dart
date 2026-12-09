// Lỗi đang báo là deprecation của 'package:flutter/material.dart' (cùng kết quả với các file lib, nằm trong cơ sở 16 cảnh báo của analyze).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/widgets/capture_mode_sheet.dart';

void main() {
  late List<CaptureMode?> results;

  setUp(() {
    results = [];
  });

  /// Màn gốc có một nút mở bảng chọn; kết quả được ghi vào [results].
  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                results.add(await showCaptureModeSheet(context));
              },
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows both capture options with their subtitles', (
    tester,
  ) async {
    await openSheet(tester);

    expect(find.widgetWithText(ListTile, 'Chụp ảnh'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Quét trực tiếp'), findsOneWidget);
    expect(
      find.text('Chụp một ảnh rồi nhận dạng và sửa chính tả'),
      findsOneWidget,
    );
    expect(
      find.text('Chĩa camera vào chữ, giữ yên máy để quét'),
      findsOneWidget,
    );
    expect(results, isEmpty);
  });

  testWidgets('tapping "Chụp ảnh" returns CaptureMode.capture and closes', (
    tester,
  ) async {
    await openSheet(tester);

    await tester.tap(find.widgetWithText(ListTile, 'Chụp ảnh'));
    await tester.pumpAndSettle();

    expect(results, [CaptureMode.capture]);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('tapping "Quét trực tiếp" returns CaptureMode.live and closes', (
    tester,
  ) async {
    await openSheet(tester);

    await tester.tap(find.widgetWithText(ListTile, 'Quét trực tiếp'));
    await tester.pumpAndSettle();

    expect(results, [CaptureMode.live]);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets(
    'a second tap on an option during the exit animation is ignored',
    (tester) async {
      await openSheet(tester);

      await tester.tap(find.widgetWithText(ListTile, 'Chụp ảnh'));
      // Sheet is still animating out: the tiles are still in the tree.
      await tester.pump();
      await tester.tap(find.widgetWithText(ListTile, 'Chụp ảnh'));
      await tester.pumpAndSettle();

      expect(results, [CaptureMode.capture]);
      expect(find.text('Mở'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dismissing the sheet without a choice returns null', (
    tester,
  ) async {
    await openSheet(tester);

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(results, [null]);
    expect(find.byType(ListTile), findsNothing);
  });
}
