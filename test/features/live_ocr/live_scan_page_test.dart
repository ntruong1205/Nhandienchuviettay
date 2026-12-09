import 'dart:async';
import 'dart:typed_data';

// Lỗi đang báo là deprecation của 'package:flutter/material.dart' (cùng kết quả với các file lib, nằm trong cơ sở 16 cảnh báo của analyze).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/live_ocr/domain/live_camera_source.dart';
import 'package:nhandienchuviettay/features/live_ocr/presentation/live_scan_page.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';
import 'package:nhandienchuviettay/features/translation/domain/text_translator.dart';

import '../translation/fake_text_translator.dart';

/// Nguồn camera giả: đẩy khung độ sáng thủ công, đếm chụp và giải phóng.
///
/// [openPending] giữ việc mở camera chưa xong cho tới khi test gọi [completeOpen] hoặc [failOpen].
/// [disposeGate] nếu có thì [dispose] chờ nó (dùng để giả lập giải phóng không bao giờ xong).
class FakeLiveCamera implements LiveCameraSource, LiveCameraOpening {
  FakeLiveCamera({bool openPending = false}) {
    if (!openPending) _opened.complete();
  }

  final StreamController<LumaFrame> _frames =
      StreamController<LumaFrame>.broadcast();
  final Completer<void> _opened = Completer<void>();
  Completer<void>? disposeGate;
  int captureCount = 0;
  int disposeCount = 0;

  @override
  Stream<LumaFrame> get frames => _frames.stream;

  @override
  Future<void> get opened => _opened.future;

  void completeOpen() => _opened.complete();

  void failOpen(Object error) => _opened.completeError(error);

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
///
/// Lý do: `StreamSubscription.cancel()` không có tác vụ nào để chờ thì trả về
/// `Future._nullFuture`, một future dùng chung đã hoàn tất tạo ngoài vùng FakeAsync của test.
/// Callback gắn vào nó được xếp vào hàng đợi microtask gốc, và `tester.pump()` không chạy hàng
/// đợi đó (đã kiểm chứng: `pump(Duration(seconds: 1))` vẫn chưa giải phóng camera). Đây là
/// tác dụng của harness, không phải thứ tự phụ thuộc trong app, app chạy trên event loop thật.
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
    '(c) camera không hoàn tất giải phóng vẫn không chặn việc đóng màn',
    (tester) async {
      recognizer.respond = (_) async => 'Em đi học';
      factory = () {
        final camera = FakeLiveCamera()..disposeGate = Completer<void>();
        cameras.add(camera);
        return camera;
      };
      await openPage(tester);
      await pushStill(tester, cameras.single, 100, 4);

      await tester.tap(find.widgetWithText(FilledButton, 'Dùng văn bản này'));
      await flush(tester);

      expect(results, ['Em đi học']);
      expect(find.text('Mở'), findsOneWidget);
      expect(cameras.single.disposeCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '(d) thiếu quyền camera: hiện thông báo, nút quay lại và nút thử lại',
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

  testWidgets('(d) luồng camera báo thiếu quyền sau khi mở: hiện thông báo', (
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
    '(d) factory ném lỗi chung: hiện thông báo lỗi chung, "Thử lại" dựng camera mới đúng một lần',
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
      expect(find.text('Giữ yên máy để quét'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('(d) bấm "Thử lại" hai lần liên tiếp chỉ dựng một camera mới', (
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
    '(f) app xuống nền (paused) thì giải phóng camera, resumed thì dựng camera mới',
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
    '(f) inactive (hộp thoại quyền, lớp phủ hệ thống) không làm gì với camera',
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
    '(f) paused khi đang mở camera, rồi lỗi quyền đến: hiện thông báo, resumed không dựng lại, "Thử lại" dựng đúng một lần',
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
      // Khi app đang paused, framework không lên lịch khung hình (framesEnabled = false),
      // nên thông báo chỉ được dựng sau resumed. Trạng thái lỗi đã được ghi ngay khi mở thất bại.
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
    '(f) lỗi quyền đồng bộ rồi paused và resumed: không tự mở lại, vẫn hiện thông báo',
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

  testWidgets(
    '(h) đang ở trạng thái tạm dừng, chạm vào khung xem trước gọi resume(): quét lại',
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
      expect(recognizer.paths, hasLength(1));

      now = now.add(const Duration(seconds: 31));
      cameras.single.push(100);
      await settle(tester);
      expect(find.text('Đã tạm dừng, chạm để quét tiếp'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('live-preview')));
      await settle(tester);
      expect(find.text('Đã tạm dừng, chạm để quét tiếp'), findsNothing);

      cameras.single.push(100);
      await settle(tester);
      expect(recognizer.paths, hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );

  group('dịch sang tiếng Anh', () {
    late DateTime now;

    setUp(() => now = DateTime(2026, 12, 9, 9));

    Future<void> pumpLive(WidgetTester tester, {TextTranslator? translator}) {
      return tester.pumpWidget(
        MaterialApp(
          home: LiveScanPage(
            recognizer: recognizer,
            cameraFactory: factory,
            now: () => now,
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
      await pushStill(tester, cameras.single, 100, 4);

      expect(recognizedText('Em đi học'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.text('Bản dịch'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'công tắc mặc định tắt; bật thì bản dịch hiện dưới văn bản gốc',
      (tester) async {
        recognizer.respond = (_) async => 'Em đi học';
        final translator = FakeTextTranslator(
          respond: (_) async => const TranslationOk('I go to school'),
        );
        await pumpLive(tester, translator: translator);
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
      'văn bản đổi hai lần nhanh: chỉ hiện kết quả của lần mới nhất',
      (tester) async {
        recognizer.respond = (_) async => 'Câu một';
        final translator = FakeTextTranslator();
        await pumpLive(tester, translator: translator);
        await pushStill(tester, cameras.single, 100, 4);
        await toggleTranslation(tester);
        expect(translator.calls, ['Câu một']);

        now = now.add(const Duration(seconds: 2));
        recognizer.respond = (_) async => 'Câu hai';
        await pushStill(tester, cameras.single, 200, 4);
        expect(translator.calls, ['Câu một', 'Câu hai']);

        translator.complete(1, const TranslationOk('Second sentence'));
        await settle(tester);
        expect(find.text('Second sentence'), findsOneWidget);

        // Kết quả của văn bản cũ đến muộn phải bị bỏ.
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
      await pushStill(tester, cameras.single, 100, 4);

      await toggleTranslation(tester);

      expect(find.text('Không dịch được.'), findsOneWidget);
      expect(recognizedText('Em đi học'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('chưa có chữ hoặc chữ rỗng: bật công tắc không gọi translate', (
      tester,
    ) async {
      final translator = FakeTextTranslator(
        respond: (text) async => TranslationOk('EN: $text'),
      );
      await pumpLive(tester, translator: translator);
      await toggleTranslation(tester);
      expect(translator.calls, isEmpty);

      recognizer.respond = (_) async => '   ';
      await pushStill(tester, cameras.single, 100, 4);

      expect(translator.calls, isEmpty);
      expect(find.text('Bản dịch'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tắt công tắc: bản dịch biến mất và không gọi translate nữa', (
      tester,
    ) async {
      recognizer.respond = (_) async => 'Em đi học';
      final translator = FakeTextTranslator(
        respond: (text) async => TranslationOk('EN: $text'),
      );
      await pumpLive(tester, translator: translator);
      await pushStill(tester, cameras.single, 100, 4);
      await toggleTranslation(tester);
      expect(find.text('EN: Em đi học'), findsOneWidget);

      await toggleTranslation(tester);

      expect(tester.widget<SwitchListTile>(switchTile()).value, isFalse);
      expect(find.text('EN: Em đi học'), findsNothing);
      expect(find.text('Bản dịch'), findsNothing);

      now = now.add(const Duration(seconds: 2));
      recognizer.respond = (_) async => 'Bạn là học sinh';
      await pushStill(tester, cameras.single, 200, 4);

      expect(recognizedText('Bạn là học sinh'), findsOneWidget);
      expect(translator.calls, ['Em đi học']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('màn bị đóng khi đang dịch: kết quả đến muộn không gây lỗi', (
      tester,
    ) async {
      recognizer.respond = (_) async => 'Em đi học';
      final translator = FakeTextTranslator();
      await pumpLive(tester, translator: translator);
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
