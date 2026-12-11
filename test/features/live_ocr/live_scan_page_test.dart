import 'dart:async';
import 'dart:typed_data';

// Lỗi đang báo là deprecation của 'package:flutter/material.dart' (cùng kết quả với các file lib, nằm trong cơ sở 16 cảnh báo của analyze).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/live_ocr/data/camera_live_source.dart';
import 'package:nhandienchuviettay/features/live_ocr/domain/live_camera_source.dart';
import 'package:nhandienchuviettay/features/live_ocr/presentation/live_scan_page.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';
import 'package:nhandienchuviettay/features/translation/domain/text_translator.dart';

import '../translation/fake_text_translator.dart';

/// Nguồn camera giả: đẩy khung độ sáng thủ công, đếm chụp, lấy nét và giải phóng.
///
/// [openPending] giữ việc mở camera chưa xong cho tới khi test gọi [completeOpen] hoặc [failOpen].
/// [disposeGate] nếu có thì [dispose] chờ nó (dùng để giả lập giải phóng không bao giờ xong).
class FakeLiveCamera
    implements
        LiveCameraSource,
        LiveCameraOpening,
        LiveCameraFocusable,
        LiveCameraPreview {
  FakeLiveCamera({bool openPending = false}) {
    if (!openPending) {
      _isOpened = true;
      _opened.complete();
    }
  }

  final StreamController<LumaFrame> _frames =
      StreamController<LumaFrame>.broadcast();
  final Completer<void> _opened = Completer<void>();
  final List<(double, double)> focusPoints = [];
  Completer<void>? disposeGate;
  bool _isOpened = false;
  int captureCount = 0;
  int disposeCount = 0;

  @override
  Stream<LumaFrame> get frames => _frames.stream;

  @override
  Future<void> get opened => _opened.future;

  @override
  Widget buildPreview() {
    if (!_isOpened) return const SizedBox.shrink();
    return const SizedBox(key: ValueKey('fake-camera-preview'));
  }

  void completeOpen() {
    _isOpened = true;
    _opened.complete();
  }

  void failOpen(Object error) => _opened.completeError(error);

  void push(int value) => _frames.add(
    LumaFrame(Uint8List.fromList(List<int>.filled(lumaFrameLength, value))),
  );

  void pushError(Object error) => _frames.addError(error);

  @override
  Future<void> focusAt(double x, double y) async {
    focusPoints.add((x, y));
  }

  @override
  Future<String> capture() async {
    captureCount++;
    return 'anh-$captureCount.jpg';
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
    final gate = disposeGate;
    if (gate != null) await gate.future;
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

Future<void> tapStartScan(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Bắt đầu quét'));
  await tester.pump();
}

const String permissionMessage =
    'Chưa cấp quyền camera. Hãy cấp quyền trong Cài đặt rồi thử lại.';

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
    'trạng thái ban đầu hiện hướng dẫn và nút "Bắt đầu quét"; đứng yên không tự quét',
    (tester) async {
      recognizer.respond = (_) async => 'Em đi học';
      await openPage(tester);

      expect(
        find.text('Chạm để lấy nét, rồi bấm Bắt đầu quét'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Bắt đầu quét'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Dùng văn bản này'),
        findsNothing,
      );
      expect(cameras, hasLength(1));

      await pushStill(tester, cameras.single, 100, 5);
      expect(cameras.single.captureCount, 0);
      expect(recognizer.paths, isEmpty);
      expect(find.byKey(const ValueKey('live-result-card')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'khi camera mở xong (opened hoàn tất) tự dựng lại để hiện preview dù chưa có khung hình hay thao tác',
    (tester) async {
      factory = () {
        final camera = FakeLiveCamera(openPending: true);
        cameras.add(camera);
        return camera;
      };
      await openPage(tester);

      expect(find.byKey(const ValueKey('fake-camera-preview')), findsNothing);

      cameras.single.completeOpen();
      await settle(tester);

      expect(find.byKey(const ValueKey('fake-camera-preview')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'chạm vào khung camera gọi focusAt chuẩn hóa, hiện vòng lấy nét, thoát ngay không sót timer',
    (tester) async {
      await openPage(tester);

      await tester.tap(find.byKey(const ValueKey('live-preview')));
      await tester.pump();

      expect(cameras.single.focusPoints, hasLength(1));
      final (nx, ny) = cameras.single.focusPoints.single;
      expect(nx, inInclusiveRange(0.0, 1.0));
      expect(ny, inInclusiveRange(0.0, 1.0));
      expect(
        find.byKey(const ValueKey('live-focus-indicator')),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Quay lại'));
      await flush(tester);

      expect(find.text('Mở'), findsOneWidget);
      expect(cameras.single.disposeCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'bấm "Bắt đầu quét" và giữ yên: hiện thẻ kết quả nổi bật cỡ lớn, có nút Quét lại và Dùng văn bản này',
    (tester) async {
      recognizer.respond = (_) async => 'Em đi học';
      await openPage(tester);

      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 100, 4);

      expect(recognizer.paths, hasLength(1));
      expect(find.byKey(const ValueKey('live-result-card')), findsOneWidget);
      expect(find.text('KẾT QUẢ QUÉT'), findsOneWidget);
      final selectable = tester.widget<SelectableText>(
        recognizedText('Em đi học'),
      );
      expect(selectable.style?.fontSize, greaterThanOrEqualTo(22));
      expect(find.widgetWithText(OutlinedButton, 'Quét lại'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Dùng văn bản này'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sau khi hiện kết quả: khung đổi cảnh và đứng yên vẫn không tự quét đè',
    (tester) async {
      recognizer.respond = (_) async => 'Em đi học';
      await openPage(tester);

      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 100, 4);
      expect(cameras.single.captureCount, 1);

      recognizer.respond = (_) async => 'Chữ mới';
      await pushStill(tester, cameras.single, 200, 5);

      expect(cameras.single.captureCount, 1);
      expect(recognizedText('Em đi học'), findsOneWidget);
      expect(recognizedText('Chữ mới'), findsNothing);
    },
  );

  testWidgets(
    'bấm "Quét lại" xóa kết quả cũ, quay lại canh khung và cho quét lượt mới',
    (tester) async {
      recognizer.respond = (_) async => 'Em đi học';
      await openPage(tester);

      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 100, 4);
      expect(recognizedText('Em đi học'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Quét lại'));
      await tester.pump();

      expect(find.byKey(const ValueKey('live-result-card')), findsNothing);
      expect(recognizedText('Em đi học'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Bắt đầu quét'), findsOneWidget);

      recognizer.respond = (_) async => 'Bạn đi học';
      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 200, 4);

      expect(cameras.single.captureCount, 2);
      expect(recognizedText('Bạn đi học'), findsOneWidget);
    },
  );

  testWidgets(
    'bấm "Dùng văn bản này" trả đúng chữ, đóng màn và giải phóng camera một lần',
    (tester) async {
      recognizer.respond = (_) async => 'Em đi học';
      await openPage(tester);
      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 100, 4);

      await tester.tap(find.widgetWithText(FilledButton, 'Dùng văn bản này'));
      await flush(tester);

      expect(results, ['Em đi học']);
      expect(find.text('Mở'), findsOneWidget);
      expect(cameras.single.disposeCount, 1);
    },
  );

  testWidgets('camera không hoàn tất giải phóng vẫn không chặn việc đóng màn', (
    tester,
  ) async {
    recognizer.respond = (_) async => 'Em đi học';
    factory = () {
      final camera = FakeLiveCamera()..disposeGate = Completer<void>();
      cameras.add(camera);
      return camera;
    };
    await openPage(tester);
    await tapStartScan(tester);
    await pushStill(tester, cameras.single, 100, 4);

    await tester.tap(find.widgetWithText(FilledButton, 'Dùng văn bản này'));
    await flush(tester);

    expect(results, ['Em đi học']);
    expect(find.text('Mở'), findsOneWidget);
    expect(cameras.single.disposeCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'kết quả rỗng hiện thẻ thông báo và nút Quét lại quay về Bắt đầu quét',
    (tester) async {
      recognizer.respond = (_) async => '   ';
      await openPage(tester);

      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 100, 4);

      expect(find.byKey(const ValueKey('live-notice-card')), findsOneWidget);
      expect(
        find.text('Chưa thấy chữ trong ảnh. Hãy canh nét rồi quét lại.'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Quét lại'));
      await tester.pump();

      expect(find.byKey(const ValueKey('live-notice-card')), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Bắt đầu quét'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'recognize ném lỗi: hiện thông báo lỗi quét và nút Quét lại quay về Bắt đầu quét',
    (tester) async {
      recognizer.respond = (_) async => throw StateError('nhận dạng lỗi');
      await openPage(tester);

      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 100, 4);

      expect(find.byKey(const ValueKey('live-notice-card')), findsOneWidget);
      expect(
        find.text('Không đọc được lần này. Hãy thử quét lại.'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Quét lại'));
      await tester.pump();

      expect(find.widgetWithText(FilledButton, 'Bắt đầu quét'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'thiếu quyền camera: hiện thông báo, nút quay lại và nút thử lại',
    (tester) async {
      factory = () => throw const LiveCameraUnavailable(
        LiveCameraUnavailableKind.permissionDenied,
      );
      await openPage(tester);

      expect(find.text(permissionMessage), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Thử lại'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Quay lại'));
      await flush(tester);

      expect(find.text('Mở'), findsOneWidget);
      expect(results, [null]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'không có camera: hiện "Thiết bị không có camera." và nút quay lại',
    (tester) async {
      factory = () =>
          throw const LiveCameraUnavailable(LiveCameraUnavailableKind.noCamera);
      await openPage(tester);

      expect(find.text('Thiết bị không có camera.'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Quay lại'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('luồng camera báo thiếu quyền sau khi mở: hiện thông báo', (
    tester,
  ) async {
    await openPage(tester);

    cameras.single.pushError(
      const LiveCameraUnavailable(LiveCameraUnavailableKind.permissionDenied),
    );
    await settle(tester);

    expect(find.text(permissionMessage), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Thử lại'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'luồng camera lỗi chung: "Thử lại" giải phóng camera cũ và tạo camera mới',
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
      expect(find.widgetWithText(FilledButton, 'Bắt đầu quét'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'factory ném lỗi chung: hiện thông báo lỗi chung, "Thử lại" dựng camera mới đúng một lần',
    (tester) async {
      var calls = 0;
      factory = () {
        calls++;
        if (calls == 1) throw StateError('không mở được camera');
        final camera = FakeLiveCamera();
        cameras.add(camera);
        return camera;
      };
      await openPage(tester);

      expect(find.text('Camera gặp lỗi, chưa quét được.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Thử lại'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Thử lại'));
      await flush(tester);

      expect(calls, 2);
      expect(cameras, hasLength(1));
      expect(find.widgetWithText(FilledButton, 'Bắt đầu quét'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('bấm "Thử lại" hai lần liên tiếp chỉ dựng một camera mới', (
    tester,
  ) async {
    var calls = 0;
    factory = () {
      calls++;
      if (calls == 1) throw StateError('không mở được camera');
      final camera = FakeLiveCamera();
      cameras.add(camera);
      return camera;
    };
    await openPage(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Thử lại'));
    await tester.tap(find.widgetWithText(FilledButton, 'Thử lại'));
    await flush(tester);

    expect(calls, 2);
    expect(cameras, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('rời màn bằng nút quay lại: dispose nguồn camera đúng một lần', (
    tester,
  ) async {
    await openPage(tester);

    await tester.tap(find.byTooltip('Quay lại'));
    await flush(tester);

    expect(find.text('Mở'), findsOneWidget);
    expect(cameras.single.disposeCount, 1);
    await tester.pumpWidget(const SizedBox());
    expect(cameras.single.disposeCount, 1);
  });

  testWidgets(
    'app xuống nền (paused) thì giải phóng camera, resumed thì dựng camera mới',
    (tester) async {
      await openPage(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);
      expect(cameras.first.disposeCount, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(cameras, hasLength(2));
      expect(cameras.last.disposeCount, 0);
      expect(find.widgetWithText(FilledButton, 'Bắt đầu quét'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'inactive (hộp thoại quyền, lớp phủ hệ thống) không làm gì với camera',
    (tester) async {
      await openPage(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await settle(tester);

      expect(cameras, hasLength(1));
      expect(cameras.single.disposeCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'paused khi đang mở camera, rồi lỗi quyền đến: hiện thông báo, resumed không dựng lại, "Thử lại" dựng đúng một lần',
    (tester) async {
      factory = () {
        final camera = FakeLiveCamera(openPending: true);
        cameras.add(camera);
        return camera;
      };
      await openPage(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);
      expect(cameras.single.disposeCount, 1);

      cameras.single.failOpen(
        const LiveCameraUnavailable(LiveCameraUnavailableKind.permissionDenied),
      );
      await settle(tester);
      expect(cameras, hasLength(1));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(cameras, hasLength(1), reason: 'không tự mở lại sau lỗi quyền');
      expect(find.text(permissionMessage), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Thử lại'));
      await flush(tester);
      expect(cameras, hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lỗi quyền đồng bộ rồi paused và resumed: không tự mở lại, vẫn hiện thông báo',
    (tester) async {
      var calls = 0;
      factory = () {
        calls++;
        if (calls == 1) {
          throw const LiveCameraUnavailable(
            LiveCameraUnavailableKind.permissionDenied,
          );
        }
        final camera = FakeLiveCamera();
        cameras.add(camera);
        return camera;
      };
      await openPage(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);

      expect(calls, 1);
      expect(find.text(permissionMessage), findsOneWidget);
    },
  );

  testWidgets('khung màn nhỏ 360x640 hiển thị kết quả dài không tràn khung', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    recognizer.respond = (_) async =>
        List<String>.filled(20, 'Em là học sinh chăm ngoan.').join(' ');

    await openPage(tester);
    await tapStartScan(tester);
    await pushStill(tester, cameras.single, 100, 4);

    expect(find.byKey(const ValueKey('live-result-card')), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Quét lại'), findsOneWidget);
    expect(
      find.widgetWithText(FilledButton, 'Dùng văn bản này'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  group('dịch sang tiếng Anh', () {
    Future<void> pumpLive(WidgetTester tester, {TextTranslator? translator}) {
      return tester.pumpWidget(
        MaterialApp(
          home: LiveScanPage(
            recognizer: recognizer,
            cameraFactory: factory,
            translator: translator,
          ),
        ),
      );
    }

    Finder switchTile() =>
        find.widgetWithText(SwitchListTile, 'Dịch sang tiếng Anh');

    Future<void> toggleTranslation(WidgetTester tester) async {
      await tester.tap(switchTile());
      await settle(tester);
    }

    testWidgets('không có translator: không có công tắc dịch', (tester) async {
      recognizer.respond = (_) async => 'Em đi học';
      await pumpLive(tester);
      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 100, 4);

      expect(recognizedText('Em đi học'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.text('Bản dịch'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'công tắc mặc định tắt; bật thì bản dịch hiện dưới văn bản gốc trong thẻ kết quả',
      (tester) async {
        recognizer.respond = (_) async => 'Em đi học';
        final translator = FakeTextTranslator(
          respond: (_) async => const TranslationOk('I go to school'),
        );
        await pumpLive(tester, translator: translator);
        await tapStartScan(tester);
        await pushStill(tester, cameras.single, 100, 4);

        expect(tester.widget<SwitchListTile>(switchTile()).value, isFalse);
        expect(find.text('I go to school'), findsNothing);

        await toggleTranslation(tester);

        expect(tester.widget<SwitchListTile>(switchTile()).value, isTrue);
        expect(translator.calls, ['Em đi học']);
        expect(find.text('Bản dịch'), findsOneWidget);
        expect(find.text('I go to school'), findsOneWidget);
        expect(recognizedText('Em đi học'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('I go to school')).dy,
          greaterThan(tester.getTopLeft(recognizedText('Em đi học')).dy),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'cách ly bản dịch qua lần "Quét lại": kết quả dịch của lần 1 đến muộn bị bỏ qua',
      (tester) async {
        recognizer.respond = (_) async => 'Câu một';
        final translator = FakeTextTranslator();
        await pumpLive(tester, translator: translator);
        await tapStartScan(tester);
        await pushStill(tester, cameras.single, 100, 4);
        await toggleTranslation(tester);
        expect(translator.calls, ['Câu một']);

        await tester.tap(find.widgetWithText(OutlinedButton, 'Quét lại'));
        await tester.pump();
        expect(find.byKey(const ValueKey('live-result-card')), findsNothing);

        recognizer.respond = (_) async => 'Câu hai';
        await tapStartScan(tester);
        await pushStill(tester, cameras.single, 200, 4);
        expect(translator.calls, ['Câu một', 'Câu hai']);

        translator.complete(1, const TranslationOk('Second sentence'));
        await settle(tester);
        expect(find.text('Second sentence'), findsOneWidget);

        // Kết quả của lần quét cũ đến muộn phải bị bỏ.
        translator.complete(0, const TranslationOk('First sentence'));
        await settle(tester);
        expect(find.text('First sentence'), findsNothing);
        expect(find.text('Second sentence'), findsOneWidget);
        expect(recognizedText('Câu hai'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('cần tải mô hình: hiện dòng hướng dẫn, văn bản gốc vẫn hiện', (
      tester,
    ) async {
      recognizer.respond = (_) async => 'Em đi học';
      final translator = FakeTextTranslator(
        respond: (_) async => const TranslationNeedsModelDownload(),
      );
      await pumpLive(tester, translator: translator);
      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 100, 4);

      await toggleTranslation(tester);

      expect(
        find.text(
          'Cần Wi-Fi lần đầu để tải mô hình dịch (tiếng Việt và tiếng Anh).',
        ),
        findsOneWidget,
      );
      expect(recognizedText('Em đi học'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dịch lỗi: hiện "Không dịch được.", văn bản gốc vẫn hiện', (
      tester,
    ) async {
      recognizer.respond = (_) async => 'Em đi học';
      final translator = FakeTextTranslator(
        respond: (_) async => TranslationFailed(StateError('hỏng')),
      );
      await pumpLive(tester, translator: translator);
      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 100, 4);

      await toggleTranslation(tester);

      expect(find.text('Không dịch được.'), findsOneWidget);
      expect(recognizedText('Em đi học'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'tắt công tắc: bản dịch biến mất và không gọi translate cho lần quét sau',
      (tester) async {
        recognizer.respond = (_) async => 'Em đi học';
        final translator = FakeTextTranslator(
          respond: (text) async => TranslationOk('EN: $text'),
        );
        await pumpLive(tester, translator: translator);
        await tapStartScan(tester);
        await pushStill(tester, cameras.single, 100, 4);
        await toggleTranslation(tester);
        expect(find.text('EN: Em đi học'), findsOneWidget);

        await toggleTranslation(tester);

        expect(tester.widget<SwitchListTile>(switchTile()).value, isFalse);
        expect(find.text('EN: Em đi học'), findsNothing);
        expect(find.text('Bản dịch'), findsNothing);

        await tester.tap(find.widgetWithText(OutlinedButton, 'Quét lại'));
        await tester.pump();
        recognizer.respond = (_) async => 'Bạn là học sinh';
        await tapStartScan(tester);
        await pushStill(tester, cameras.single, 200, 4);

        expect(recognizedText('Bạn là học sinh'), findsOneWidget);
        expect(translator.calls, ['Em đi học']);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('màn bị đóng khi đang dịch: kết quả đến muộn không gây lỗi', (
      tester,
    ) async {
      recognizer.respond = (_) async => 'Em đi học';
      final translator = FakeTextTranslator();
      await pumpLive(tester, translator: translator);
      await tapStartScan(tester);
      await pushStill(tester, cameras.single, 100, 4);
      await toggleTranslation(tester);
      expect(translator.calls, ['Em đi học']);

      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      translator.complete(0, const TranslationOk('I go to school'));
      await settle(tester);

      expect(tester.takeException(), isNull);
    });
  });
}
