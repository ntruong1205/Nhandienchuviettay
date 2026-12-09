import 'dart:async';
import 'dart:typed_data';

// Project-wide Flutter material-package deprecation, also reported in the other tests; suppressed here so the analyze baseline stays 16.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/live_ocr/domain/live_camera_source.dart';
import 'package:nhandienchuviettay/features/live_ocr/presentation/live_scan_page.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';

/// Nguồn camera giả: đẩy khung độ sáng thủ công, đếm chụp và giải phóng.
class FakeLiveCamera implements LiveCameraSource {
  final StreamController<LumaFrame> _frames =
      StreamController<LumaFrame>.broadcast();
  int captureCount = 0;
  int disposeCount = 0;

  @override
  Stream<LumaFrame> get frames => _frames.stream;

  void push(int value) => _frames.add(
    LumaFrame(Uint8List.fromList(List<int>.filled(lumaFrameLength, value))),
  );

  void pushError(Object error) => _frames.addError(error);

  @override
  Future<String> capture() async {
    captureCount++;
    return 'anh-$captureCount.jpg';
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
  }
}

/// Nhận dạng giả: ghi đường dẫn ảnh, kết quả do [respond] quyết định.
class FakeRecognizer implements PhotoTextRecognizer {
  final List<String> paths = [];
  Future<String> Function(String path) respond = (_) async => '';

  @override
  Future<String> recognize(String imagePath) {
    paths.add(imagePath);
    return respond(imagePath);
  }
}

/// Nhường một vòng event loop thật (không hẹn giờ), rồi dựng lại khung hình.
/// Chuỗi giải phóng camera chạy qua vòng event loop thật, `pump()` thường không đủ.
Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}

/// Như [settle] nhưng chạy tới khi khung hình ổn định, dùng sau thao tác bấm.
Future<void> flush(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

Future<void> pushStill(
  WidgetTester tester,
  FakeLiveCamera camera,
  int value,
  int count,
) async {
  for (var i = 0; i < count; i++) {
    camera.push(value);
    await settle(tester);
  }
}

void main() {
  late FakeRecognizer recognizer;
  late List<FakeLiveCamera> cameras;
  late LiveCameraSource Function() factory;
  late List<String?> results;

  setUp(() {
    recognizer = FakeRecognizer();
    cameras = [];
    results = [];
    factory = () {
      final camera = FakeLiveCamera();
      cameras.add(camera);
      return camera;
    };
  });

  /// Màn gốc có một nút mở màn quét; kết quả pop được ghi vào [results].
  Future<void> openPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                results.add(
                  await showLiveScanPage(
                    context,
                    recognizer: recognizer,
                    cameraFactory: factory,
                  ),
                );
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

  Finder recognizedText(String text) => find.byWidgetPredicate(
    (widget) => widget is SelectableText && widget.data == text,
  );

  testWidgets(
    '(a) trạng thái ban đầu hiện "Giữ yên máy để quét", nút dùng bị tắt',
    (tester) async {
      await openPage(tester);

      expect(find.text('Giữ yên máy để quét'), findsOneWidget);
      expect(cameras, hasLength(1));
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Dùng văn bản này'),
      );
      expect(button.onPressed, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('(b) khung đứng yên và recognize trả chữ: hiện chữ và bật nút', (
    tester,
  ) async {
    recognizer.respond = (_) async => 'Em đi học';
    await openPage(tester);

    await pushStill(tester, cameras.single, 100, 4);

    expect(recognizer.paths, hasLength(1));
    expect(recognizedText('Em đi học'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Dùng văn bản này'),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets(
    '(c) bấm "Dùng văn bản này" trả đúng chữ, đóng màn và giải phóng camera một lần',
    (tester) async {
      recognizer.respond = (_) async => 'Em đi học';
      await openPage(tester);
      await pushStill(tester, cameras.single, 100, 4);

      await tester.tap(find.widgetWithText(FilledButton, 'Dùng văn bản này'));
      await flush(tester);

      expect(results, ['Em đi học']);
      expect(find.text('Mở'), findsOneWidget);
      expect(cameras.single.disposeCount, 1);
    },
  );

  testWidgets(
    '(d) thiếu quyền camera: hiện thông báo và nút quay lại, không ném lỗi',
    (tester) async {
      factory = () => throw const LiveCameraUnavailable(
        LiveCameraUnavailableKind.permissionDenied,
      );
      await openPage(tester);

      expect(
        find.text(
          'Chưa cấp quyền camera. Hãy cấp quyền trong Cài đặt rồi thử lại.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Quay lại'));
      await flush(tester);

      expect(find.text('Mở'), findsOneWidget);
      expect(results, [null]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '(d) không có camera: hiện "Thiết bị không có camera." và nút quay lại',
    (tester) async {
      factory = () =>
          throw const LiveCameraUnavailable(LiveCameraUnavailableKind.noCamera);
      await openPage(tester);

      expect(find.text('Thiết bị không có camera.'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Quay lại'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '(d) luồng camera báo thiếu quyền sau khi mở: hiện thông báo, không có nút thử lại',
    (tester) async {
      await openPage(tester);

      cameras.single.pushError(
        const LiveCameraUnavailable(LiveCameraUnavailableKind.permissionDenied),
      );
      await settle(tester);

      expect(
        find.text(
          'Chưa cấp quyền camera. Hãy cấp quyền trong Cài đặt rồi thử lại.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Thử lại'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '(d) luồng camera lỗi chung: "Thử lại" giải phóng camera cũ và tạo camera mới',
    (tester) async {
      await openPage(tester);

      cameras.single.pushError(StateError('camera hỏng'));
      await settle(tester);
      expect(find.text('Camera gặp lỗi, chưa quét được.'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Thử lại'));
      await flush(tester);

      expect(cameras, hasLength(2));
      expect(cameras.first.disposeCount, 1);
      expect(cameras.last.disposeCount, 0);
      expect(find.text('Giữ yên máy để quét'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '(e) rời màn bằng nút quay lại: dispose nguồn camera đúng một lần',
    (tester) async {
      await openPage(tester);

      await tester.tap(find.byTooltip('Quay lại'));
      await flush(tester);

      expect(find.text('Mở'), findsOneWidget);
      expect(cameras.single.disposeCount, 1);
      await tester.pumpWidget(const SizedBox());
      expect(cameras.single.disposeCount, 1);
    },
  );

  testWidgets(
    '(f) app xuống nền thì giải phóng camera, quay lại thì dựng camera mới',
    (tester) async {
      await openPage(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);
      expect(cameras.first.disposeCount, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(cameras, hasLength(2));
      expect(cameras.last.disposeCount, 0);
      expect(find.text('Giữ yên máy để quét'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '(g) recognize ném lỗi: hiện "Không đọc được lần này", chữ cũ vẫn giữ',
    (tester) async {
      var now = DateTime(2026, 12, 9, 9);
      recognizer.respond = (_) async => 'Em đi học';
      await tester.pumpWidget(
        MaterialApp(
          home: LiveScanPage(
            recognizer: recognizer,
            cameraFactory: factory,
            now: () => now,
          ),
        ),
      );
      await pushStill(tester, cameras.single, 100, 4);
      expect(recognizedText('Em đi học'), findsOneWidget);

      now = now.add(const Duration(seconds: 2));
      recognizer.respond = (_) async => throw StateError('nhận dạng lỗi');
      await pushStill(tester, cameras.single, 200, 4);

      expect(find.text('Không đọc được lần này'), findsOneWidget);
      expect(recognizedText('Em đi học'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
