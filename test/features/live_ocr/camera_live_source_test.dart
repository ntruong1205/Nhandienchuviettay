import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/live_ocr/data/camera_live_source.dart';
import 'package:nhandienchuviettay/features/live_ocr/domain/live_camera_source.dart';

void main() {
  group('lumaFrameFromYPlane', () {
    test('khung đúng kích thước: trả khung 1024 byte với giá trị gốc', () {
      final frame = CameraLiveSource.lumaFrameFromYPlane(
        planeCount: 3,
        bytesPerPixel: 1,
        bytes: Uint8List.fromList(List<int>.filled(64 * 64, 100)),
        width: 64,
        height: 64,
        bytesPerRow: 64,
      );

      expect(frame, isNotNull);
      expect(frame!.luma, hasLength(lumaFrameLength));
      expect(frame.luma.every((value) => value == 100), isTrue);
    });

    test('khung sai độ dài là lỗi tạm: trả null, không ném lỗi (khung sau vẫn được xử lý)', () {
      final frame = CameraLiveSource.lumaFrameFromYPlane(
        planeCount: 1,
        bytesPerPixel: 1,
        bytes: Uint8List(10),
        width: 64,
        height: 64,
        bytesPerRow: 64,
      );

      expect(frame, isNull);
    });

    test('bytesPerPixel khác 1 là lỗi định dạng vĩnh viễn: ném StateError', () {
      expect(
        () => CameraLiveSource.lumaFrameFromYPlane(
          planeCount: 1,
          bytesPerPixel: 2,
          bytes: Uint8List(64 * 64 * 2),
          width: 64,
          height: 64,
          bytesPerRow: 128,
        ),
        throwsStateError,
      );
    });

    test('bytesPerPixel null (iOS) được chấp nhận như mặt phẳng Y phẳng', () {
      final frame = CameraLiveSource.lumaFrameFromYPlane(
        planeCount: 2,
        bytesPerPixel: null,
        bytes: Uint8List.fromList(List<int>.filled(64 * 64, 7)),
        width: 64,
        height: 64,
        bytesPerRow: 64,
      );

      expect(frame, isNotNull);
    });

    test(
      'không có mặt phẳng nào là lỗi định dạng vĩnh viễn: ném StateError',
      () {
        expect(
          () => CameraLiveSource.lumaFrameFromYPlane(
            planeCount: 0,
            bytesPerPixel: 1,
            bytes: Uint8List(0),
            width: 64,
            height: 64,
            bytesPerRow: 64,
          ),
          throwsStateError,
        );
      },
    );
  });

  group('recordCapture', () {
    test(
      'đã giải phóng trong lúc chờ chụp: xoá ảnh vừa chụp, ném StateError',
      () async {
        final dir = Directory.systemTemp.createTempSync(
          'live_ocr_capture_test_',
        );
        addTearDown(() => dir.deleteSync(recursive: true));
        final file = File('${dir.path}/anh.jpg')..writeAsBytesSync([1, 2, 3]);
        final source = CameraLiveSource();
        await source.dispose();

        await expectLater(source.recordCapture(file.path), throwsStateError);

        expect(file.existsSync(), isFalse);
      },
    );

    test(
      'chưa giải phóng: giữ ảnh vừa chụp, và dispose sau đó xoá ảnh đó',
      () async {
        final dir = Directory.systemTemp.createTempSync(
          'live_ocr_capture_test_',
        );
        addTearDown(() => dir.deleteSync(recursive: true));
        final file = File('${dir.path}/anh.jpg')..writeAsBytesSync([1, 2, 3]);
        final source = CameraLiveSource();

        final path = await source.recordCapture(file.path);

        expect(path, file.path);
        expect(file.existsSync(), isTrue);
        await source.dispose();
        expect(file.existsSync(), isFalse);
      },
    );
  });

  group('deleteCaptureQuietly', () {
    test('xoá tệp ảnh đã chụp', () async {
      final dir = Directory.systemTemp.createTempSync('live_ocr_capture_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/anh.jpg')..writeAsBytesSync([1, 2, 3]);

      await CameraLiveSource.deleteCaptureQuietly(file.path);

      expect(file.existsSync(), isFalse);
    });

    test('tệp không tồn tại thì không ném lỗi', () async {
      await CameraLiveSource.deleteCaptureQuietly(
        '${Directory.systemTemp.path}/khong_ton_tai_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );
    });
  });

  group('focusAt', () {
    test('clampNormalizedPoint giới hạn tọa độ về đoạn [0.0, 1.0]', () {
      expect(
        CameraLiveSource.clampNormalizedPoint(-0.2, 1.5),
        const Offset(0.0, 1.0),
      );
      expect(
        CameraLiveSource.clampNormalizedPoint(0.35, 0.75),
        const Offset(0.35, 0.75),
      );
    });

    test(
      'focusAt trên nguồn chưa khởi tạo hoặc đã dispose không ném lỗi',
      () async {
        final source = CameraLiveSource();
        await source.focusAt(0.5, 0.5);
        await source.dispose();
        await source.focusAt(0.5, 0.5);
      },
    );
  });
}
