import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/live_ocr/application/live_ocr_controller.dart';
import 'package:nhandienchuviettay/features/live_ocr/domain/live_camera_source.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';

LumaFrame frameOf(int value) =>
    LumaFrame(Uint8List.fromList(List<int>.filled(lumaFrameLength, value)));

/// Camera giả: đẩy khung hình thủ công, đếm capture và dispose.
class FakeCamera implements LiveCameraSource {
  final StreamController<LumaFrame> _frames =
      StreamController<LumaFrame>.broadcast();
  int captureCount = 0;
  int disposeCount = 0;
  Object? captureError;

  /// Nếu đặt, capture() chờ completer này trước khi trả về.
  Completer<String>? captureGate;

  @override
  Stream<LumaFrame> get frames => _frames.stream;

  bool get hasFrameListener => _frames.hasListener;

  void push(int value) => _frames.add(frameOf(value));

  void pushFrame(LumaFrame frame) => _frames.add(frame);

  void pushError(Object error) => _frames.addError(error);

  @override
  Future<String> capture() async {
    captureCount++;
    final error = captureError;
    if (error != null) throw error;
    final gate = captureGate;
    if (gate != null) await gate.future;
    return 'anh-$captureCount.jpg';
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
  }
}

/// Nhận dạng giả: ghi lại đường dẫn ảnh, kết quả do [respond] quyết định.
class FakeRecognizer implements PhotoTextRecognizer {
  final List<String> paths = [];
  Future<String> Function(String path) respond = (_) async => '';

  @override
  Future<String> recognize(String imagePath) {
    paths.add(imagePath);
    return respond(imagePath);
  }
}

/// Đồng hồ giả: thời gian chỉ tiến khi test gọi [advance].
class FakeClock {
  DateTime time = DateTime(2026, 12, 9, 9);

  DateTime call() => time;

  void advance(Duration duration) => time = time.add(duration);
}

/// Cho microtask và luồng sự kiện chạy hết, không dùng thời gian thực.
Future<void> settle() => Future<void>.delayed(Duration.zero);

Future<void> pushN(FakeCamera camera, int value, int count) async {
  for (var i = 0; i < count; i++) {
    camera.push(value);
    await settle();
  }
}

LiveOcrController buildController(
  FakeCamera camera,
  FakeRecognizer recognizer,
  FakeClock clock, {
  Duration idlePause = const Duration(seconds: 30),
}) {
  return LiveOcrController(
    camera: camera,
    recognizer: recognizer,
    idlePause: idlePause,
    now: clock.call,
  );
}

void main() {
  late FakeCamera camera;
  late FakeRecognizer recognizer;
  late FakeClock clock;

  setUp(() {
    camera = FakeCamera();
    recognizer = FakeRecognizer();
    clock = FakeClock();
  });

  test('(a) máy đứng yên và cảnh đã đổi: capture và recognize đúng một lần, đi qua các trạng thái', () async {
    recognizer.respond = (_) async => 'xin chào';
    final controller = buildController(camera, recognizer, clock);
    final statuses = <LiveOcrStatus>[];
    controller.addListener(() => statuses.add(controller.status));

    controller.start();
    expect(controller.status, LiveOcrStatus.starting);

    await pushN(camera, 10, 4);

    expect(camera.captureCount, 1);
    expect(recognizer.paths, ['anh-1.jpg']);
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'xin chào');
    expect(statuses, [
      LiveOcrStatus.waitingForStillCamera,
      LiveOcrStatus.reading,
      LiveOcrStatus.showing,
    ]);
    await controller.disposeController();
  });

  test('(b) đang recognize mà cảnh đứng yên và đổi: không capture lần hai, không xếp hàng', () async {
    final gate = Completer<String>();
    recognizer.respond = (_) => gate.future;
    final controller = buildController(camera, recognizer, clock)..start();

    await pushN(camera, 10, 4);
    expect(camera.captureCount, 1);
    expect(controller.status, LiveOcrStatus.reading);

    clock.advance(const Duration(seconds: 2));
    await pushN(camera, 200, 4); // cảnh đổi và đứng yên, trong khi đang đọc
    expect(camera.captureCount, 1);
    expect(recognizer.paths.length, 1);

    gate.complete('một');
    await settle();
    expect(
      camera.captureCount,
      1,
      reason: 'hoàn tất không kích hoạt lần chụp xếp hàng',
    );
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'một');

    recognizer.respond = (_) async => 'hai';
    camera.push(200);
    await settle();
    expect(
      camera.captureCount,
      2,
      reason: 'khung kế tiếp mới kích hoạt lần quét mới',
    );
    expect(controller.text, 'hai');
    await controller.disposeController();
  });

  test('(c) hai lần quét cách nhau dưới minInterval thì lần sau bị hoãn, rồi chạy đúng một lần khi đủ thời gian', () async {
    recognizer.respond = (_) async => 'a';
    final controller = buildController(camera, recognizer, clock)..start();

    await pushN(camera, 10, 4);
    expect(camera.captureCount, 1);

    clock.advance(const Duration(milliseconds: 500));
    await pushN(camera, 200, 4); // đứng yên và đã đổi, nhưng chưa đủ 1500 ms
    expect(camera.captureCount, 1, reason: 'lần sau bị hoãn');

    clock.advance(
      const Duration(milliseconds: 1100),
    ); // tổng 1600 ms từ lần quét đầu
    camera.push(200);
    await settle();
    expect(
      camera.captureCount,
      2,
      reason: 'lần hoãn chạy khi khung kế tiếp tới',
    );

    await pushN(camera, 200, 5);
    expect(camera.captureCount, 2, reason: 'không xếp hàng thêm lần nào');
    await controller.disposeController();
  });

  test(
    '(d) kết quả rỗng không ghi đè text đang có, status vẫn showing',
    () async {
      recognizer.respond = (_) async => 'A';
      final controller = buildController(camera, recognizer, clock)..start();
      await pushN(camera, 10, 4);
      expect(controller.text, 'A');

      clock.advance(const Duration(seconds: 2));
      recognizer.respond = (_) async => '';
      await pushN(camera, 200, 4);

      expect(camera.captureCount, 2);
      expect(controller.text, 'A');
      expect(controller.status, LiveOcrStatus.showing);
      await controller.disposeController();
    },
  );

  test(
    '(d) kết quả rỗng khi chưa có text thì quay về chờ máy đứng yên',
    () async {
      recognizer.respond = (_) async => '';
      final controller = buildController(camera, recognizer, clock)..start();

      await pushN(camera, 10, 4);

      expect(camera.captureCount, 1);
      expect(controller.text, '');
      expect(controller.status, LiveOcrStatus.waitingForStillCamera);
      await controller.disposeController();
    },
  );

  test('(e) recognize ném lỗi: status error, giữ text, không quét lại khi cảnh không đổi, resume() quét lại', () async {
    recognizer.respond = (_) async => 'A';
    final controller = buildController(camera, recognizer, clock)..start();
    await pushN(camera, 10, 4);
    expect(controller.text, 'A');

    clock.advance(const Duration(seconds: 2));
    recognizer.respond = (_) async => throw StateError('nhận dạng lỗi');
    await pushN(camera, 200, 4);

    expect(camera.captureCount, 2);
    expect(controller.status, LiveOcrStatus.error);
    expect(controller.error, isA<StateError>());
    expect(controller.text, 'A');

    clock.advance(const Duration(seconds: 2));
    await pushN(camera, 200, 3); // cảnh không đổi so với lúc lỗi
    expect(camera.captureCount, 2, reason: 'không quét lại khi cảnh không đổi');
    expect(controller.status, LiveOcrStatus.error);

    recognizer.respond = (_) async => 'B';
    controller.resume();
    camera.push(200);
    await settle();

    expect(camera.captureCount, 3);
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'B');
    expect(controller.error, isNull);
    await controller.disposeController();
  });

  test('(e) sau lỗi, khung đứng yên và cảnh đã đổi thì quét lại', () async {
    recognizer.respond = (_) async => throw StateError('nhận dạng lỗi');
    final controller = buildController(camera, recognizer, clock)..start();
    await pushN(camera, 10, 4);
    expect(controller.status, LiveOcrStatus.error);

    clock.advance(const Duration(seconds: 2));
    recognizer.respond = (_) async => 'C';
    await pushN(camera, 50, 4);

    expect(camera.captureCount, 2);
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'C');
    await controller.disposeController();
  });

  test('(e) chụp ném lỗi: status error và không gọi recognize', () async {
    camera.captureError = StateError('chụp lỗi');
    final controller = buildController(camera, recognizer, clock)..start();

    await pushN(camera, 10, 4);

    expect(camera.captureCount, 1);
    expect(recognizer.paths, isEmpty);
    expect(controller.status, LiveOcrStatus.error);
    expect(controller.text, '');
    await controller.disposeController();
  });

  test('(f) cảnh không đổi trong idlePause thì paused, không capture nữa cho tới khi cảnh đổi', () async {
    recognizer.respond = (_) async => 'A';
    final controller = buildController(
      camera,
      recognizer,
      clock,
      idlePause: const Duration(seconds: 5),
    )..start();
    await pushN(camera, 10, 4);
    expect(controller.status, LiveOcrStatus.showing);

    clock.advance(const Duration(seconds: 5));
    camera.push(10);
    await settle();
    expect(controller.status, LiveOcrStatus.paused);
    expect(camera.captureCount, 1);

    clock.advance(const Duration(seconds: 1));
    await pushN(camera, 10, 2);
    expect(controller.status, LiveOcrStatus.paused);
    expect(camera.captureCount, 1);

    clock.advance(const Duration(seconds: 1));
    await pushN(camera, 200, 4); // cảnh đổi và đứng yên
    expect(camera.captureCount, 2);
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'A');
    await controller.disposeController();
  });

  test('(f) resume() khi đang paused thì quét lại dù cảnh không đổi', () async {
    recognizer.respond = (_) async => 'A';
    final controller = buildController(
      camera,
      recognizer,
      clock,
      idlePause: const Duration(seconds: 5),
    )..start();
    await pushN(camera, 10, 4);

    clock.advance(const Duration(seconds: 5));
    camera.push(10);
    await settle();
    expect(controller.status, LiveOcrStatus.paused);

    controller.resume();
    expect(controller.status, LiveOcrStatus.waitingForStillCamera);
    camera.push(10);
    await settle();

    expect(camera.captureCount, 2);
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'A');
    await controller.disposeController();
  });

  test('(g) disposeController() huỷ đăng ký khung hình, gọi camera.dispose() đúng một lần, không notify sau đó', () async {
    final gate = Completer<String>();
    recognizer.respond = (_) => gate.future;
    final controller = buildController(camera, recognizer, clock)..start();
    await pushN(camera, 10, 4);
    expect(controller.status, LiveOcrStatus.reading);

    var notifications = 0;
    controller.addListener(() => notifications++);

    await controller.disposeController();
    expect(camera.disposeCount, 1);
    expect(camera.hasFrameListener, isFalse);

    final before = notifications;
    await pushN(camera, 200, 4);
    gate.complete('ghi');
    await settle();

    expect(notifications, before, reason: 'không notify sau khi huỷ');
    expect(controller.text, '');

    await controller.disposeController();
    expect(
      camera.disposeCount,
      1,
      reason: 'lần gọi lại không dispose camera lần nữa',
    );
  });

  test('lỗi từ luồng khung hình đặt status error và giữ text', () async {
    final controller = buildController(camera, recognizer, clock)..start();

    camera.pushError(StateError('camera hỏng'));
    await settle();

    expect(controller.status, LiveOcrStatus.error);
    expect(controller.error, isA<StateError>());
    expect(controller.text, '');
    await controller.disposeController();
  });

  test('dispose lúc đang chờ capture: khi capture xong không gọi recognize và không notify', () async {
    final captureGate = Completer<String>();
    camera.captureGate = captureGate;
    final controller = buildController(camera, recognizer, clock)..start();
    await pushN(camera, 10, 4);
    expect(camera.captureCount, 1);
    expect(controller.status, LiveOcrStatus.reading);

    var notifications = 0;
    controller.addListener(() => notifications++);
    await controller.disposeController();
    final before = notifications;

    captureGate.complete('anh-gate.jpg');
    await settle();

    expect(
      recognizer.paths,
      isEmpty,
      reason: 'không OCR trên camera đã giải phóng',
    );
    expect(notifications, before);
    expect(controller.text, '');
  });

  test('dispose() một mình huỷ đăng ký khung hình, dispose camera đúng một lần, khung sau đó không notify', () async {
    recognizer.respond = (_) async => 'A';
    final controller = buildController(camera, recognizer, clock)..start();
    await pushN(camera, 10, 4);
    expect(controller.status, LiveOcrStatus.showing);

    var notifications = 0;
    controller.addListener(() => notifications++);
    controller.dispose();
    await settle();

    expect(camera.disposeCount, 1);
    expect(camera.hasFrameListener, isFalse);

    final before = notifications;
    await pushN(camera, 200, 4);
    expect(notifications, before);
    expect(camera.captureCount, 1);

    await controller.disposeController();
    expect(
      camera.disposeCount,
      1,
      reason: 'disposeController() sau dispose() không dispose lại',
    );
  });

  test('lỗi luồng khung hình trong lúc đang đọc: kết quả đọc xong không ghi đè status error hay xoá error', () async {
    final gate = Completer<String>();
    recognizer.respond = (_) => gate.future;
    final controller = buildController(camera, recognizer, clock)..start();
    await pushN(camera, 10, 4);
    expect(controller.status, LiveOcrStatus.reading);

    final streamError = StateError('camera hỏng');
    camera.pushError(streamError);
    await settle();
    expect(controller.status, LiveOcrStatus.error);

    gate.complete('kết quả');
    await settle();

    expect(controller.status, LiveOcrStatus.error);
    expect(controller.error, same(streamError));
    await controller.disposeController();
  });

  test('khung sai độ dài: status error với ArgumentError, không có lỗi chưa bắt được', () async {
    final controller = buildController(camera, recognizer, clock)..start();

    camera.pushFrame(LumaFrame(Uint8List(10)));
    await settle();

    expect(controller.status, LiveOcrStatus.error);
    expect(controller.error, isA<ArgumentError>());
    expect(controller.text, '');
    expect(recognizer.paths, isEmpty);
    await controller.disposeController();
  });

  test('khung sai độ dài là lỗi tạm: khung đúng kế tiếp đưa status về chờ và xoá error', () async {
    final controller = buildController(camera, recognizer, clock)..start();
    camera.pushFrame(LumaFrame(Uint8List(10)));
    await settle();
    expect(controller.status, LiveOcrStatus.error);

    await pushN(camera, 10, 1);

    expect(controller.status, LiveOcrStatus.waitingForStillCamera);
    expect(controller.error, isNull);
    await controller.disposeController();
  });

  test('lỗi luồng là vĩnh viễn: khung sau đó không quét, resume() không khôi phục, status và error giữ nguyên', () async {
    recognizer.respond = (_) async => 'A';
    final controller = buildController(camera, recognizer, clock)..start();
    final streamError = StateError('camera hỏng');
    camera.pushError(streamError);
    await settle();
    expect(controller.status, LiveOcrStatus.error);

    // Luồng vẫn phát khung ổn định và đã đổi cảnh so với mốc ban đầu.
    await pushN(camera, 10, 4);
    expect(camera.captureCount, 0, reason: 'luồng đã chết: không chụp');
    expect(recognizer.paths, isEmpty);
    expect(controller.status, LiveOcrStatus.error);
    expect(controller.error, same(streamError));

    controller.resume();
    await pushN(camera, 200, 4);
    expect(
      camera.captureCount,
      0,
      reason: 'resume() không khôi phục luồng đã chết',
    );
    expect(controller.status, LiveOcrStatus.error);
    expect(controller.error, same(streamError));
    await controller.disposeController();
  });

  test('disposeController() rồi dispose(): camera.dispose() đúng một lần, không assert, không notify', () async {
    final controller = buildController(camera, recognizer, clock)..start();
    var notifications = 0;
    controller.addListener(() => notifications++);

    await controller.disposeController();
    final before = notifications;
    controller
        .dispose(); // không được ném lỗi "dispose đã gọi" của ChangeNotifier
    await settle();

    expect(camera.disposeCount, 1);
    expect(camera.hasFrameListener, isFalse);
    expect(notifications, before);
  });

  test('resume() lúc đang đọc: đúng một lần quét cưỡng bức sau đó', () async {
    final gate = Completer<String>();
    recognizer.respond = (_) => gate.future;
    final controller = buildController(camera, recognizer, clock)..start();
    await pushN(camera, 10, 4);
    expect(camera.captureCount, 1);

    controller.resume();
    clock.advance(const Duration(seconds: 2));
    gate.complete('một');
    await settle();
    expect(
      camera.captureCount,
      1,
      reason: 'hoàn tất lần đọc không tự quét thêm',
    );

    await pushN(camera, 10, 1);
    expect(
      camera.captureCount,
      2,
      reason: 'khung đứng yên kế tiếp quét đúng một lần',
    );
    await pushN(camera, 10, 5);
    expect(
      camera.captureCount,
      2,
      reason: 'không quét thêm khi cảnh không đổi',
    );
    expect(controller.text, 'một');
    await controller.disposeController();
  });

  test('minInterval: đúng 1500 ms thì quét (>=), 1499 ms thì không', () async {
    recognizer.respond = (_) async => 'a';
    final controller = buildController(camera, recognizer, clock)..start();
    await pushN(camera, 10, 4);
    expect(camera.captureCount, 1);

    clock.advance(const Duration(milliseconds: 1499));
    await pushN(camera, 200, 4);
    expect(camera.captureCount, 1, reason: '1499 ms chưa đủ');

    clock.advance(const Duration(milliseconds: 1));
    camera.push(200);
    await settle();
    expect(camera.captureCount, 2, reason: 'đúng 1500 ms thì quét');
    await controller.disposeController();
  });
}
