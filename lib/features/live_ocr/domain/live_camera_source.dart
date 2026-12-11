import 'dart:typed_data';

/// Cạnh ảnh độ sáng dùng để so sánh độ đứng yên (32 × 32 điểm).
const int lumaFrameSide = 32;

/// Số byte của một khung độ sáng: 32 × 32 điểm, mỗi điểm 0–255.
const int lumaFrameLength = lumaFrameSide * lumaFrameSide;

/// Khung độ sáng thu nhỏ của luồng xem trước camera.
final class LumaFrame {
  const LumaFrame(this.luma);

  /// [lumaFrameLength] byte, điểm sáng 0–255.
  final Uint8List luma;
}

enum LiveCameraUnavailableKind { permissionDenied, noCamera }

/// Camera không dùng được và không do lỗi tạm: người dùng cần cấp quyền hoặc thiết bị không có camera.
final class LiveCameraUnavailable implements Exception {
  const LiveCameraUnavailable(this.kind);

  final LiveCameraUnavailableKind kind;

  @override
  String toString() => 'LiveCameraUnavailable($kind)';
}

/// Nguồn có bước mở camera riêng. [opened] hoàn tất khi camera sẵn sàng, hoặc báo lỗi
/// (thường là [LiveCameraUnavailable]) kể cả khi nguồn đã được giải phóng trước đó.
abstract interface class LiveCameraOpening {
  Future<void> get opened;
}

/// Nguồn camera hỗ trợ chạm để lấy nét tại tọa độ chuẩn hóa (x, y trong đoạn 0..1).
abstract interface class LiveCameraFocusable {
  Future<void> focusAt(double x, double y);
}

/// Nguồn ảnh trực tiếp: phát khung độ sáng và chụp ảnh tĩnh khi cần.
abstract interface class LiveCameraSource {
  /// Phát tối đa khoảng 6 khung hình mỗi giây.
  Stream<LumaFrame> get frames;

  /// Chụp ảnh tĩnh và trả về đường dẫn tới file ảnh.
  Future<String> capture();

  Future<void> dispose();
}
