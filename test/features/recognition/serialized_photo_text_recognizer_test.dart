import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/recognition/data/serialized_photo_text_recognizer.dart';
import 'package:nhandienchuviettay/features/recognition/domain/photo_text_recognizer.dart';

/// Nhường vài vòng microtask để các future đã sẵn sàng được chạy; không dùng hẹn giờ.
Future<void> _drain() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.value();
  }
}

/// Nhận dạng giả: ghi thứ tự bắt đầu, đếm số lần chạy đồng thời, kết quả do [respond] quyết định.
final class _RecordingRecognizer implements PhotoTextRecognizer {
  _RecordingRecognizer(this.respond);

  final Future<String> Function(String path) respond;
  final List<String> started = [];
  int active = 0;
  int maxActive = 0;

  @override
  Future<String> recognize(String imagePath) async {
    started.add(imagePath);
    active++;
    if (active > maxActive) maxActive = active;
    try {
      return await respond(imagePath);
    } finally {
      active--;
    }
  }
}

void main() {
  test('lần gọi thứ hai chỉ bắt đầu khi lần đầu đã hoàn tất', () async {
    final first = Completer<String>();
    final inner = _RecordingRecognizer(
      (path) => path == 'a.jpg' ? first.future : Future.value('B'),
    );
    final gate = SerializedPhotoTextRecognizer(inner);

    final callA = gate.recognize('a.jpg');
    final callB = gate.recognize('b.jpg');
    await _drain();

    expect(inner.started, ['a.jpg']);

    first.complete('A');
    expect(await callA, 'A');
    expect(await callB, 'B');
    expect(inner.started, ['a.jpg', 'b.jpg']);
    expect(inner.maxActive, 1);
  });

  test('lỗi của lần đầu không chặn và không làm hỏng lần sau; mỗi bên nhận kết quả riêng', () async {
    final first = Completer<String>();
    final inner = _RecordingRecognizer(
      (path) => path == 'a.jpg' ? first.future : Future.value('B'),
    );
    final gate = SerializedPhotoTextRecognizer(inner);

    final callA = gate.recognize('a.jpg');
    final callB = gate.recognize('b.jpg');
    await _drain();

    first.completeError(StateError('hỏng'));
    await expectLater(callA, throwsStateError);
    expect(await callB, 'B');
    expect(inner.maxActive, 1);
  });

  test('lỗi ném đồng bộ từ lần đầu cũng không chặn lần sau', () async {
    final inner = _RecordingRecognizer((path) {
      if (path == 'a.jpg') throw StateError('đồng bộ');
      return Future.value('B');
    });
    final gate = SerializedPhotoTextRecognizer(inner);

    final callA = gate.recognize('a.jpg');
    final callB = gate.recognize('b.jpg');

    await expectLater(callA, throwsStateError);
    expect(await callB, 'B');
    expect(inner.started, ['a.jpg', 'b.jpg']);
  });

  test('ba lần gọi chạy đúng thứ tự FIFO, mỗi lần chỉ sau lần trước', () async {
    final completers = {
      'a.jpg': Completer<String>(),
      'b.jpg': Completer<String>(),
      'c.jpg': Completer<String>(),
    };
    final inner = _RecordingRecognizer((path) => completers[path]!.future);
    final gate = SerializedPhotoTextRecognizer(inner);

    final a = gate.recognize('a.jpg');
    final b = gate.recognize('b.jpg');
    final c = gate.recognize('c.jpg');
    await _drain();
    expect(inner.started, ['a.jpg']);

    completers['a.jpg']!.complete('kết quả A');
    expect(await a, 'kết quả A');
    await _drain();
    expect(inner.started, ['a.jpg', 'b.jpg']);

    completers['b.jpg']!.complete('kết quả B');
    expect(await b, 'kết quả B');
    await _drain();
    expect(inner.started, ['a.jpg', 'b.jpg', 'c.jpg']);

    completers['c.jpg']!.complete('kết quả C');
    expect(await c, 'kết quả C');
    expect(inner.maxActive, 1);
  });

  test('gọi khi không có lần nào đang chạy vẫn trả kết quả ngay', () async {
    final inner = _RecordingRecognizer((_) => Future.value('một mình'));
    final gate = SerializedPhotoTextRecognizer(inner);

    expect(await gate.recognize('a.jpg'), 'một mình');
    expect(inner.started, ['a.jpg']);
  });
}
