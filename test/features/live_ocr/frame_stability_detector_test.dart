import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/live_ocr/application/frame_stability_detector.dart';
import 'package:nhandienchuviettay/features/live_ocr/domain/live_camera_source.dart';

LumaFrame frameOf(int value) =>
    LumaFrame(Uint8List.fromList(List<int>.filled(lumaFrameLength, value)));

/// Khung nền [base], riêng [count] byte đầu có giá trị [changed].
LumaFrame partialFrame(int base, int changed, int count) {
  final bytes = List<int>.filled(lumaFrameLength, base);
  for (var i = 0; i < count; i++) {
    bytes[i] = changed;
  }
  return LumaFrame(Uint8List.fromList(bytes));
}

void main() {
  group('FrameStabilityDetector.isStable', () {
    test(
      'cần ba chênh liên tiếp dưới ngưỡng, tức bốn khung kể cả khung đầu',
      () {
        final detector = FrameStabilityDetector();

        detector.addFrame(frameOf(100));
        expect(detector.isStable, isFalse, reason: 'khung 1 không có chênh');
        detector.addFrame(frameOf(100));
        expect(detector.isStable, isFalse, reason: 'mới 1 chênh');
        detector.addFrame(frameOf(100));
        expect(detector.isStable, isFalse, reason: 'mới 2 chênh');
        detector.addFrame(frameOf(100));
        expect(detector.isStable, isTrue, reason: 'đủ 3 chênh liên tiếp');
      },
    );

    test('chênh 100 (lớn hơn ngưỡng 6.0 một khoảng lớn) đặt lại bộ đếm', () {
      final detector = FrameStabilityDetector();
      for (var i = 0; i < 4; i++) {
        detector.addFrame(frameOf(100));
      }
      expect(detector.isStable, isTrue);

      detector.addFrame(frameOf(200)); // chênh 100 -> đặt lại
      expect(detector.isStable, isFalse);
      detector.addFrame(frameOf(200)); // chênh 0 -> 1
      expect(detector.isStable, isFalse);
      detector.addFrame(frameOf(200)); // -> 2
      expect(detector.isStable, isFalse);
      detector.addFrame(frameOf(200)); // -> 3
      expect(detector.isStable, isTrue);
    });

    test('chênh đúng bằng stableThreshold (6.0) bị tính là không ổn định', () {
      final detector = FrameStabilityDetector();
      for (var i = 0; i < 4; i++) {
        detector.addFrame(frameOf(100));
      }
      detector.addFrame(frameOf(106)); // chênh 6.0 = ngưỡng
      expect(detector.isStable, isFalse);
      detector.addFrame(frameOf(106));
      detector.addFrame(frameOf(106));
      expect(detector.isStable, isFalse, reason: 'mới 2 chênh sau khi đặt lại');
      detector.addFrame(frameOf(106));
      expect(detector.isStable, isTrue);
    });

    test('chênh 5.0 (dưới ngưỡng 6.0) vẫn được đếm', () {
      final detector = FrameStabilityDetector();
      detector.addFrame(frameOf(100));
      detector.addFrame(frameOf(105));
      detector.addFrame(frameOf(105));
      detector.addFrame(frameOf(105));
      expect(detector.isStable, isTrue);
    });

    test(
      'độ chênh là trung bình tuyệt đối theo điểm, không phải giá trị lớn nhất',
      () {
        // 256 điểm lệch 20 -> trung bình 5.0 (< 6.0): vẫn đếm là ổn định.
        // Nếu dùng giá trị lớn nhất (20) thì đã đặt lại bộ đếm.
        final detector = FrameStabilityDetector();
        detector.addFrame(frameOf(100));
        detector.addFrame(partialFrame(100, 120, 256));
        detector.addFrame(partialFrame(100, 120, 256));
        detector.addFrame(partialFrame(100, 120, 256));
        expect(detector.isStable, isTrue);
      },
    );

    test('khung sai độ dài 1024 byte ném ArgumentError', () {
      final detector = FrameStabilityDetector();
      expect(
        () => detector.addFrame(LumaFrame(Uint8List(10))),
        throwsArgumentError,
      );
    });

    test('resetStability() xóa trạng thái đứng yên và đòi hỏi đủ số khung ổn định mới', () {
      final detector = FrameStabilityDetector();
      for (var i = 0; i < 4; i++) {
        detector.addFrame(frameOf(100));
      }
      expect(detector.isStable, isTrue);

      detector.resetStability();
      expect(detector.isStable, isFalse);

      for (var i = 0; i < 3; i++) {
        detector.addFrame(frameOf(100));
        expect(detector.isStable, isFalse);
      }
      detector.addFrame(frameOf(100));
      expect(detector.isStable, isTrue);
    });
  });

  group('FrameStabilityDetector.changedSinceCapture', () {
    test('markCaptured() khi chưa có khung nào bị bỏ qua, changedSinceCapture vẫn true đến lần markCaptured() có khung', () {
      final detector = FrameStabilityDetector();
      detector.markCaptured(); // chưa có khung: không có mốc để so sánh
      expect(detector.changedSinceCapture, isTrue);

      detector.addFrame(frameOf(100));
      expect(detector.changedSinceCapture, isTrue, reason: 'vẫn chưa có mốc');

      detector.markCaptured(); // lần này có khung: mốc là khung 100
      detector.addFrame(frameOf(100));
      expect(detector.changedSinceCapture, isFalse);
    });

    test('true trước markCaptured() đầu tiên, kể cả khi chưa có khung nào', () {
      final detector = FrameStabilityDetector();
      expect(detector.changedSinceCapture, isTrue);

      detector.addFrame(frameOf(100));
      expect(detector.changedSinceCapture, isTrue);
    });

    test('sau markCaptured(), khung giống khung đã chụp thì false', () {
      final detector = FrameStabilityDetector();
      detector.addFrame(frameOf(100));
      detector.markCaptured();

      detector.addFrame(frameOf(100));
      expect(detector.changedSinceCapture, isFalse);
    });

    test(
      'chênh đúng bằng changedThreshold (12.0) thì false, vượt quá thì true',
      () {
        final detector = FrameStabilityDetector();
        detector.addFrame(frameOf(100));
        detector.markCaptured();

        detector.addFrame(frameOf(112)); // chênh 12.0, không vượt
        expect(detector.changedSinceCapture, isFalse);
        detector.addFrame(frameOf(113)); // chênh 13.0, vượt
        expect(detector.changedSinceCapture, isTrue);
      },
    );

    test('so với khung lúc chụp, không so với khung ngay trước', () {
      final detector = FrameStabilityDetector();
      detector.addFrame(frameOf(100));
      detector.markCaptured();

      detector.addFrame(frameOf(160));
      expect(detector.changedSinceCapture, isTrue);
      detector.addFrame(frameOf(100)); // quay về cảnh đã chụp
      expect(detector.changedSinceCapture, isFalse);
    });

    test('dùng trung bình: nửa số điểm lệch 30 (trung bình 15) thì true, một phần tư (7.5) thì false', () {
      final detector = FrameStabilityDetector();
      detector.addFrame(frameOf(100));
      detector.markCaptured();

      detector.addFrame(partialFrame(100, 130, 512));
      expect(detector.changedSinceCapture, isTrue);

      detector.addFrame(partialFrame(100, 130, 256));
      expect(detector.changedSinceCapture, isFalse);
    });
  });

  group('FrameStabilityDetector.downsampleLuma', () {
    test('ảnh 64×64 toàn 100 cho 1024 byte toàn 100', () {
      final plane = Uint8List.fromList(List<int>.filled(64 * 64, 100));

      final result = FrameStabilityDetector.downsampleLuma(plane, 64, 64, 64);

      expect(result.length, lumaFrameLength);
      expect(result.every((v) => v == 100), isTrue);
    });

    test('rowStride lớn hơn width thì bỏ qua phần đệm cuối mỗi hàng', () {
      const width = 64;
      const height = 64;
      const stride = 80;
      final plane = Uint8List(stride * height); // phần đệm mặc định là 0
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          plane[y * stride + x] = 100;
        }
      }

      final result = FrameStabilityDetector.downsampleLuma(
        plane,
        width,
        height,
        stride,
      );

      expect(result.length, lumaFrameLength);
      expect(result.every((v) => v == 100), isTrue);
    });

    test('lấy trung bình theo ô: nửa trái 0, nửa phải 200', () {
      const size = 64;
      final plane = Uint8List(size * size);
      for (var y = 0; y < size; y++) {
        for (var x = 32; x < size; x++) {
          plane[y * size + x] = 200;
        }
      }

      final result = FrameStabilityDetector.downsampleLuma(
        plane,
        size,
        size,
        size,
      );

      expect(result[15], 0, reason: 'ô cột 15 nằm trong nửa trái');
      expect(result[16], 200, reason: 'ô cột 16 nằm trong nửa phải');
    });

    test(
      'yPlane quá ngắn so với width, height, rowStride thì ném ArgumentError',
      () {
        expect(
          () =>
              FrameStabilityDetector.downsampleLuma(Uint8List(10), 64, 64, 64),
          throwsArgumentError,
        );
      },
    );

    test('kích thước không chia hết 32 (100×75, rowStride 104): 1024 byte, đọc trong biên, đệm không được đọc', () {
      const width = 100;
      const height = 75;
      const stride = 104;
      // Độ dài tối thiểu đúng bằng phần cần đọc; phần đệm để 0.
      final plane = Uint8List(stride * (height - 1) + width);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          plane[y * stride + x] = 77;
        }
      }

      final result = FrameStabilityDetector.downsampleLuma(
        plane,
        width,
        height,
        stride,
      );

      expect(result.length, lumaFrameLength);
      expect(result.every((v) => v == 77), isTrue);
    });

    test('ô 2×2 có 0,0,0,255 cho 64: lấy trung bình rồi làm tròn nửa lên, (tổng + n/2) ~/ n = (255 + 2) ~/ 4', () {
      const size = 64;
      final plane = Uint8List(size * size);
      plane[size + 1] = 255; // điểm (1,1); các điểm (0,0), (1,0), (0,1) bằng 0

      final result = FrameStabilityDetector.downsampleLuma(
        plane,
        size,
        size,
        size,
      );

      expect(result[0], 64);
      expect(result[1], 0, reason: 'ô kế bên không chứa 255');
    });
  });
}
