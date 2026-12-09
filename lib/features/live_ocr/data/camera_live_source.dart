import 'dart:async';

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

/// Camera sau trên thiết bị thật, dựng trên [CameraController].
///
/// Phát khung độ sáng 32 × 32 khoảng 6 lần mỗi giây lấy từ mặt phẳng Y của luồng yuv420.
/// Mở camera ngay khi tạo; lỗi mở camera được phát qua [frames] như lỗi luồng.
final class CameraLiveSource implements LiveCameraSource {
  CameraLiveSource() {
    unawaited(_open());
  }

  static const Duration _minFrameGap = Duration(milliseconds: 167);

  final StreamController<LumaFrame> _frames =
      StreamController<LumaFrame>.broadcast();
  final Stopwatch _clock = Stopwatch()..start();
  CameraController? _controller;
  Duration? _lastFrameAt;
  bool _disposed = false;
  bool _badFormat = false;
  Future<void>? _disposeFuture;

  @override
  Stream<LumaFrame> get frames => _frames.stream;

  /// Xem trước camera; trống cho tới khi camera khởi tạo xong.
  Widget buildPreview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    return CameraPreview(controller);
  }

  Future<void> _open() async {
    try {
      final cameras = await availableCameras();
      if (_disposed) return;
      if (cameras.isEmpty) {
        throw const LiveCameraUnavailable(LiveCameraUnavailableKind.noCamera);
      }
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
      _fail(
        _permissionDeniedCodes.contains(error.code)
            ? const LiveCameraUnavailable(
                LiveCameraUnavailableKind.permissionDenied,
              )
            : error,
      );
    } catch (error) {
      _fail(error);
    }
  }

  void _onImage(CameraImage image) {
    if (_disposed || _frames.isClosed || _badFormat) return;
    final now = _clock.elapsed;
    final last = _lastFrameAt;
    if (last != null && now - last < _minFrameGap) return;
    _lastFrameAt = now;
    if (image.planes.isEmpty) {
      _badFormat = true;
      _frames.addError(StateError('Ảnh camera không có mặt phẳng nào.'));
      return;
    }
    final plane = image.planes.first;
    // Mặt phẳng Y của yuv420 trên Android có bytesPerPixel = 1; iOS để trống (null).
    // Giá trị khác 1 nghĩa là bố cục không phải Y phẳng, không được đưa vào bộ phát hiện.
    final bytesPerPixel = plane.bytesPerPixel;
    if (bytesPerPixel != null && bytesPerPixel != 1) {
      _badFormat = true;
      _frames.addError(
        StateError(
          'Định dạng ảnh camera không được hỗ trợ: mặt phẳng Y có bytesPerPixel=$bytesPerPixel.',
        ),
      );
      return;
    }
    try {
      final luma = FrameStabilityDetector.downsampleLuma(
        plane.bytes,
        image.width,
        image.height,
        plane.bytesPerRow,
      );
      _frames.add(LumaFrame(luma));
    } catch (error) {
      _badFormat = true;
      _frames.addError(error);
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
      return file.path;
    } finally {
      if (wasStreaming) {
        await _restartStream(controller);
      }
    }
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
    }
  }

  void _fail(Object error) {
    if (_disposed || _frames.isClosed) return;
    _frames.addError(error);
  }
}
