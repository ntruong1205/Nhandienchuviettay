import 'dart:math' as math;
import 'dart:typed_data';

import '../domain/live_camera_source.dart';

/// Theo dõi độ đứng yên của khung hình và độ đổi so với lần chụp gần nhất.
///
/// "Độ chênh" là trung bình trị tuyệt đối hiệu từng điểm giữa hai khung,
/// thang 0–255.
final class FrameStabilityDetector {
  FrameStabilityDetector({
    this.stableThreshold = 6.0,
    this.requiredStableFrames = 3,
    this.changedThreshold = 12.0,
  });

  /// Chênh nhỏ hơn ngưỡng này được tính là đứng yên.
  final double stableThreshold;

  /// Số chênh liên tiếp dưới [stableThreshold] để coi là ổn định.
  final int requiredStableFrames;

  /// Chênh vượt ngưỡng này so với khung lúc chụp thì coi là cảnh đã đổi.
  final double changedThreshold;

  Uint8List? _current;
  Uint8List? _captured;
  int _stableRun = 0;

  /// Nạp khung hình mới. Khung được sao chép, nên bên gọi được tái sử dụng bộ đệm.
  void addFrame(LumaFrame frame) {
    _checkLength(frame.luma, 'frame.luma');
    final previous = _current;
    if (previous != null) {
      final diff = _meanAbsDiff(previous, frame.luma);
      if (diff < stableThreshold) {
        if (_stableRun < requiredStableFrames) _stableRun++;
      } else {
        _stableRun = 0;
      }
    }
    _current = Uint8List.fromList(frame.luma);
  }

  /// True khi có đủ [requiredStableFrames] chênh liên tiếp dưới [stableThreshold].
  bool get isStable => _stableRun >= requiredStableFrames;

  /// True cho tới khi có mốc chụp (một [markCaptured] thực sự đã ghi nhận khung).
  /// Khi đã có mốc, so khung hiện tại với khung lúc chụp và true nếu chênh vượt [changedThreshold].
  bool get changedSinceCapture {
    final captured = _captured;
    final current = _current;
    if (captured == null || current == null) return true;
    return _meanAbsDiff(captured, current) > changedThreshold;
  }

  /// Đặt lại trạng thái đứng yên để yêu cầu đủ [requiredStableFrames] chênh ổn định mới.
  void resetStability() {
    _current = null;
    _stableRun = 0;
  }

  /// Ghi nhận khung hiện tại làm mốc cảnh đã chụp.
  ///
  /// Nếu chưa có khung nào thì lời gọi bị bỏ qua: không có mốc để so sánh,
  /// [changedSinceCapture] vẫn true cho tới khi một lần [markCaptured] có khung.
  void markCaptured() {
    final current = _current;
    if (current == null) return;
    _captured = current;
  }

  /// Thu khung độ sáng [yPlane] về 32 × 32 điểm. Mỗi ô lấy trung bình các điểm
  /// nguồn nằm trong ô đó, làm tròn nửa lên: (tổng + n ~/ 2) ~/ n.
  ///
  /// Giả định [yPlane] là mặt phẳng Y của YUV420 với pixelStride = 1: mỗi byte là
  /// một điểm sáng, và [rowStride] là bước nhảy giữa các hàng. Không truyền
  /// mặt phẳng UV hoặc dữ liệu xen kẽ.
  static Uint8List downsampleLuma(
    Uint8List yPlane,
    int width,
    int height,
    int rowStride,
  ) {
    if (width <= 0 || height <= 0) {
      throw ArgumentError('width và height phải dương');
    }
    if (rowStride < width) {
      throw ArgumentError.value(
        rowStride,
        'rowStride',
        'phải không nhỏ hơn width',
      );
    }
    final required = rowStride * (height - 1) + width;
    if (yPlane.length < required) {
      throw ArgumentError.value(
        yPlane.length,
        'yPlane.length',
        'cần ít nhất $required byte',
      );
    }

    final out = Uint8List(lumaFrameLength);
    for (var gy = 0; gy < lumaFrameSide; gy++) {
      final y0 = gy * height ~/ lumaFrameSide;
      final y1 = math.max(y0 + 1, (gy + 1) * height ~/ lumaFrameSide);
      for (var gx = 0; gx < lumaFrameSide; gx++) {
        final x0 = gx * width ~/ lumaFrameSide;
        final x1 = math.max(x0 + 1, (gx + 1) * width ~/ lumaFrameSide);
        var sum = 0;
        var count = 0;
        for (var y = y0; y < y1; y++) {
          final row = y * rowStride;
          for (var x = x0; x < x1; x++) {
            sum += yPlane[row + x];
            count++;
          }
        }
        out[gy * lumaFrameSide + gx] = (sum + count ~/ 2) ~/ count;
      }
    }
    return out;
  }

  static double _meanAbsDiff(Uint8List a, Uint8List b) {
    var sum = 0;
    for (var i = 0; i < lumaFrameLength; i++) {
      sum += (a[i] - b[i]).abs();
    }
    return sum / lumaFrameLength;
  }

  static void _checkLength(Uint8List luma, String name) {
    if (luma.length != lumaFrameLength) {
      throw ArgumentError.value(
        luma.length,
        name,
        'phải dài đúng $lumaFrameLength byte',
      );
    }
  }
}
