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
) {
  return LiveOcrController(camera: camera, recognizer: recognizer);
}

void main() {
  late FakeCamera camera;
  late FakeRecognizer recognizer;

  setUp(() {
    camera = FakeCamera();
    recognizer = FakeRecognizer();
  });

  test(
    'khởi tạo ở trạng thái ready; đẩy nhiều khung đứng yên vẫn không chụp',
    () async {
      recognizer.respond = (_) async => 'xin chào';
      final controller = buildController(camera, recognizer)..start();

      expect(controller.status, LiveOcrStatus.ready);
      await pushN(camera, 10, 6);

      expect(camera.captureCount, 0);
      expect(recognizer.paths, isEmpty);
      expect(controller.status, LiveOcrStatus.ready);
      expect(controller.text, '');
      await controller.disposeController();
    },
  );

  test('khung đứng yên trước khi bấm vẫn bị đặt lại: chỉ chụp sau 4 khung ổn định mới kể từ beginScan()', () async {
    recognizer.respond = (_) async => 'xin chào';
    final controller = buildController(camera, recognizer);
    final statuses = <LiveOcrStatus>[];
    controller.addListener(() => statuses.add(controller.status));

    controller.start();
    await pushN(camera, 10, 5);
    expect(camera.captureCount, 0);

    controller.beginScan();
    expect(controller.status, LiveOcrStatus.waitingForStillCamera);

    await pushN(camera, 10, 3);
    expect(
      camera.captureCount,
      0,
      reason: 'mới 3 khung sau beginScan() chưa đủ',
    );

    camera.push(10);
    await settle();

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

  test('sau khi có kết quả (showing): đổi cảnh và đứng yên vẫn không quét lại hay ghi đè text', () async {
    recognizer.respond = (_) async => 'kết quả đầu';
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
    await pushN(camera, 10, 4);
    expect(camera.captureCount, 1);
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'kết quả đầu');

    recognizer.respond = (_) async => 'kết quả mới';
    await pushN(camera, 200, 6);

    expect(camera.captureCount, 1, reason: 'dừng tự quét sau kết quả đầu tiên');
    expect(recognizer.paths, ['anh-1.jpg']);
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'kết quả đầu');
    await controller.disposeController();
  });

  test('beginScan() khi đang waitingForStillCamera, reading hoặc showing bị bỏ qua', () async {
    final gate = Completer<String>();
    recognizer.respond = (_) => gate.future;
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
    await pushN(camera, 10, 2);
    controller.beginScan(); // đang waitingForStillCamera -> không reset/double
    await pushN(camera, 10, 2);
    expect(camera.captureCount, 1);
    expect(controller.status, LiveOcrStatus.reading);

    controller.beginScan(); // đang reading -> bỏ qua
    gate.complete('xong');
    await settle();
    expect(controller.status, LiveOcrStatus.showing);

    controller.beginScan(); // đang showing -> bỏ qua
    await pushN(camera, 200, 5);
    expect(camera.captureCount, 1);
    await controller.disposeController();
  });

  test('resetToFraming() từ showing xoá text, quay về ready và cho phép quét lại lượt mới', () async {
    recognizer.respond = (_) async => 'lần một';
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
    await pushN(camera, 10, 4);
    expect(controller.text, 'lần một');

    controller.resetToFraming();
    expect(controller.status, LiveOcrStatus.ready);
    expect(controller.text, '');
    expect(controller.error, isNull);

    // Đứng yên ở ready không tự chụp.
    await pushN(camera, 20, 4);
    expect(camera.captureCount, 1);

    recognizer.respond = (_) async => 'lần hai';
    controller.beginScan();
    await pushN(camera, 20, 4);
    expect(camera.captureCount, 2);
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'lần hai');
    await controller.disposeController();
  });

  test('resetToFraming() trong lúc đang reading bị bỏ qua', () async {
    final gate = Completer<String>();
    recognizer.respond = (_) => gate.future;
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
    await pushN(camera, 10, 4);
    expect(controller.status, LiveOcrStatus.reading);

    controller.resetToFraming();
    expect(controller.status, LiveOcrStatus.reading);

    gate.complete('đọc xong');
    await settle();
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'đọc xong');
    await controller.disposeController();
  });

  test('kết quả rỗng đặt status noText, không lặp quét, resetToFraming() quay về ready', () async {
    recognizer.respond = (_) async => '   ';
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
    await pushN(camera, 10, 4);

    expect(camera.captureCount, 1);
    expect(controller.status, LiveOcrStatus.noText);
    expect(controller.text, '');

    await pushN(camera, 200, 6);
    expect(camera.captureCount, 1, reason: 'noText không tự quét lặp lại');

    controller.resetToFraming();
    expect(controller.status, LiveOcrStatus.ready);
    await controller.disposeController();
  });

  test('recognize ném lỗi: status error, không tự quét lại, resetToFraming() xoá lỗi về ready', () async {
    recognizer.respond = (_) async => throw StateError('nhận dạng lỗi');
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
    await pushN(camera, 10, 4);

    expect(camera.captureCount, 1);
    expect(controller.status, LiveOcrStatus.error);
    expect(controller.error, isA<StateError>());
    expect(controller.text, '');

    await pushN(camera, 200, 6);
    expect(camera.captureCount, 1, reason: 'error không tự quét lặp lại');

    recognizer.respond = (_) async => 'lần sau';
    controller.resetToFraming();
    expect(controller.status, LiveOcrStatus.ready);
    expect(controller.error, isNull);

    controller.beginScan();
    await pushN(camera, 200, 4);
    expect(camera.captureCount, 2);
    expect(controller.status, LiveOcrStatus.showing);
    expect(controller.text, 'lần sau');
    await controller.disposeController();
  });

  test('chụp ném lỗi: status error và không gọi recognize', () async {
    camera.captureError = StateError('chụp lỗi');
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
    await pushN(camera, 10, 4);

    expect(camera.captureCount, 1);
    expect(recognizer.paths, isEmpty);
    expect(controller.status, LiveOcrStatus.error);
    expect(controller.text, '');
    await controller.disposeController();
  });

  test('khung sai độ dài khi đang chờ quét là lỗi tạm: khung đúng kế tiếp đưa về waitingForStillCamera', () async {
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
    camera.pushFrame(LumaFrame(Uint8List(10)));
    await settle();

    expect(controller.status, LiveOcrStatus.error);
    expect(controller.error, isA<ArgumentError>());
    expect(recognizer.paths, isEmpty);

    await pushN(camera, 10, 1);

    expect(controller.status, LiveOcrStatus.waitingForStillCamera);
    expect(controller.error, isNull);
    await controller.disposeController();
  });

  test('lỗi luồng khung hình là vĩnh viễn: beginScan(), resetToFraming() và khung mới không khôi phục', () async {
    recognizer.respond = (_) async => 'A';
    final controller = buildController(camera, recognizer)..start();
    final streamError = StateError('camera hỏng');
    camera.pushError(streamError);
    await settle();

    expect(controller.status, LiveOcrStatus.error);
    expect(controller.error, same(streamError));

    controller.resetToFraming();
    controller.beginScan();
    await pushN(camera, 10, 4);

    expect(camera.captureCount, 0);
    expect(recognizer.paths, isEmpty);
    expect(controller.status, LiveOcrStatus.error);
    expect(controller.error, same(streamError));
    await controller.disposeController();
  });

  test('lỗi luồng khung hình trong lúc đang đọc: kết quả đọc xong không ghi đè status error hay xoá error', () async {
    final gate = Completer<String>();
    recognizer.respond = (_) => gate.future;
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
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

  test('disposeController() huỷ đăng ký khung hình, gọi camera.dispose() đúng một lần, không notify sau đó', () async {
    final gate = Completer<String>();
    recognizer.respond = (_) => gate.future;
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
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

  test('dispose lúc đang chờ capture: khi capture xong không gọi recognize và không notify', () async {
    final captureGate = Completer<String>();
    camera.captureGate = captureGate;
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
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
    final controller = buildController(camera, recognizer)..start();

    controller.beginScan();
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

  test('disposeController() rồi dispose(): camera.dispose() đúng một lần, không assert, không notify', () async {
    final controller = buildController(camera, recognizer)..start();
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
}
