import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

import '../application/frame_stability_detector.dart';
import '../domain/live_camera_source.dart';

/// Mã lỗi của plugin camera khi người dùng chưa cho phép dùng camera.
const Set<String> _permissionDeniedCodes = {
  'CameraAccessDenied',
  'CameraAccessDeniedWithoutPrompt',
  'CameraAccessRestricted',
};

/// Nguồn camera có widget xem trước riêng.
abstract interface class LiveCameraPreview {
  Widget buildPreview();
}

/// Camera sau trên thiết bị thật, dựng trên [CameraController].
///
/// Phát khung độ sáng 32 × 32 khoảng 6 lần mỗi giây lấy từ mặt phẳng Y của luồng yuv420.
/// Mở camera ngay khi tạo. Lỗi mở camera đi qua hai đường: [opened] (luôn báo, kể cả sau khi
/// đã giải phóng) và [frames] (chỉ khi chưa giải phóng).
///
/// Ảnh chụp do plugin ghi vào thư mục cache. Mỗi lần chụp thành công xoá ảnh chụp trước đó;
/// ảnh cuối cùng xoá khi [dispose]. Xoá là best-effort, lỗi xoá bị bỏ qua.
final class CameraLiveSource
    implements
        LiveCameraSource,
        LiveCameraOpening,
        LiveCameraFocusable,
        LiveCameraPreview {
  CameraLiveSource() {
    _opened = _open();
    // Đã có người đợi [opened] hoặc không: lỗi đã được gắn bắt, không thành lỗi không được bắt.
    unawaited(_opened.catchError((Object _) {}));
  }

  static const Duration _minFrameGap = Duration(milliseconds: 167);

  late final Future<void> _opened;
  final StreamController<LumaFrame> _frames =
      StreamController<LumaFrame>.broadcast();
  final Stopwatch _clock = Stopwatch()..start();
  CameraController? _controller;
  Duration? _lastFrameAt;
  String? _lastCapturePath;
  bool _disposed = false;
  bool _badFormat = false;
  Future<void>? _disposeFuture;

  @override
  Future<void> get opened => _opened;

  @override
  Stream<LumaFrame> get frames => _frames.stream;

  /// Xem trước camera; trống cho tới khi camera khởi tạo xong.
  @override
  Widget buildPreview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    return CameraPreview(controller);
  }

  /// Chuyển mặt phẳng Y thành khung độ sáng 32 × 32.
  ///
  /// Trả `null` khi khung này không dùng được (kích thước hoặc bước hàng sai): đây là lỗi tạm,
  /// bên gọi bỏ khung và chờ khung kế tiếp. Ném [StateError] khi định dạng không phải Y phẳng
  /// (không có mặt phẳng, hoặc `bytesPerPixel` khác 1): lỗi vĩnh viễn, không đưa dữ liệu sai vào bộ phát hiện.
  static LumaFrame? lumaFrameFromYPlane({
    required int planeCount,
    required int? bytesPerPixel,
    required Uint8List bytes,
    required int width,
    required int height,
    required int bytesPerRow,
  }) {
    if (planeCount < 1) {
      throw StateError('Ảnh camera không có mặt phẳng nào.');
    }
    // Android yuv420: mặt phẳng Y có bytesPerPixel = 1; iOS để trống (null).
    if (bytesPerPixel != null && bytesPerPixel != 1) {
      throw StateError(
        'Định dạng ảnh camera không được hỗ trợ: mặt phẳng Y có bytesPerPixel=$bytesPerPixel.',
      );
    }
    try {
      return LumaFrame(
        FrameStabilityDetector.downsampleLuma(
          bytes,
          width,
          height,
          bytesPerRow,
        ),
      );
    } on ArgumentError {
      return null;
    }
  }

  /// Xoá một tệp ảnh chụp, bỏ qua mọi lỗi (tệp đã mất, bị khoá).
  static Future<void> deleteCaptureQuietly(String path) async {
    try {
      await File(path).delete();
    } catch (_) {
      // Best-effort: không có gì để làm thêm.
    }
  }

  Future<void> _open() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw const LiveCameraUnavailable(LiveCameraUnavailableKind.noCamera);
      }
      if (_disposed) return;
      final description = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        description,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      _controller = controller;
      await controller.initialize();
      if (_disposed) return;
      await controller.startImageStream(_onImage);
    } on CameraException catch (error) {
      final mapped = _permissionDeniedCodes.contains(error.code)
          ? LiveCameraUnavailable(LiveCameraUnavailableKind.permissionDenied)
          : error;
      _fail(mapped);
      throw mapped;
    } catch (error) {
      _fail(error);
      rethrow;
    }
  }

  void _onImage(CameraImage image) {
    if (_disposed || _frames.isClosed || _badFormat) return;
    final now = _clock.elapsed;
    final last = _lastFrameAt;
    if (last != null && now - last < _minFrameGap) return;
    _lastFrameAt = now;
    final planes = image.planes;
    final plane = planes.isEmpty ? null : planes.first;
    try {
      final frame = lumaFrameFromYPlane(
        planeCount: planes.length,
        bytesPerPixel: plane?.bytesPerPixel,
        bytes: plane?.bytes ?? Uint8List(0),
        width: image.width,
        height: image.height,
        bytesPerRow: plane?.bytesPerRow ?? 0,
      );
      // Khung sai kích thước được bỏ qua; khung đúng kế tiếp vẫn đi tiếp.
      if (frame != null) _frames.add(frame);
    } on StateError catch (error) {
      _badFormat = true;
      _frames.addError(error);
    }
  }

  /// Giới hạn tọa độ chạm chuẩn hóa về đoạn [0.0, 1.0].
  static Offset clampNormalizedPoint(double x, double y) =>
      Offset(x.clamp(0.0, 1.0), y.clamp(0.0, 1.0));

  @override
  Future<void> focusAt(double x, double y) async {
    final controller = _controller;
    if (_disposed || controller == null || !controller.value.isInitialized) {
      return;
    }
    final point = clampNormalizedPoint(x, y);
    try {
      if (controller.value.focusPointSupported) {
        await controller.setFocusMode(FocusMode.auto);
        await controller.setFocusPoint(point);
      }
      if (controller.value.exposurePointSupported) {
        await controller.setExposurePoint(point);
      }
    } catch (_) {
      // Một số máy Android báo hỗ trợ nhưng từ chối điểm lấy nét khi đang chuyển trạng thái: bỏ qua.
    }
  }

  /// Chụp ảnh tĩnh. Nếu luồng ảnh đang chạy thì dừng luồng, chụp, rồi bật lại luồng
  /// (cách này đúng trên mọi nền tảng, kể cả máy không chụp được khi đang stream).
  @override
  Future<String> capture() async {
    final controller = _controller;
    if (_disposed || controller == null || !controller.value.isInitialized) {
      throw StateError('Camera chưa sẵn sàng để chụp.');
    }
    final wasStreaming = controller.value.isStreamingImages;
    if (wasStreaming) {
      await controller.stopImageStream();
    }
    try {
      final file = await controller.takePicture();
      return await recordCapture(file.path);
    } finally {
      if (wasStreaming) {
        await _restartStream(controller);
      }
    }
  }

  /// Ghi nhận ảnh vừa chụp xong. Nếu nguồn đã giải phóng trong lúc chờ [takePicture] thì xoá
  /// ảnh đó (không để JPEG bị rò rỉ) và ném [StateError]; không ghi đường dẫn sau khi giải phóng.
  @visibleForTesting
  Future<String> recordCapture(String path) async {
    if (_disposed) {
      await deleteCaptureQuietly(path);
      throw StateError('Camera đã giải phóng trong lúc chụp.');
    }
    final previous = _lastCapturePath;
    _lastCapturePath = path;
    // Controller chỉ có một lần quét tại một thời điểm, nên ảnh trước đã được đọc xong.
    if (previous != null && previous != path) {
      await deleteCaptureQuietly(previous);
    }
    return path;
  }

  Future<void> _restartStream(CameraController controller) async {
    if (_disposed || _frames.isClosed) return;
    try {
      await controller.startImageStream(_onImage);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<void> dispose() => _disposeFuture ??= _dispose();

  Future<void> _dispose() async {
    _disposed = true;
    final controller = _controller;
    _controller = null;
    try {
      if (controller != null) {
        if (controller.value.isStreamingImages) {
          await controller.stopImageStream();
        }
        await controller.dispose();
      }
    } catch (_) {
      // Luồng đã dừng hoặc camera đã giải phóng: không còn gì để làm.
    } finally {
      await _frames.close();
      final last = _lastCapturePath;
      _lastCapturePath = null;
      if (last != null) await deleteCaptureQuietly(last);
    }
  }

  void _fail(Object error) {
    if (_disposed || _frames.isClosed) return;
    _frames.addError(error);
  }
}
