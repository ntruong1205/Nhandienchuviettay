import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../recognition/domain/photo_text_recognizer.dart';
import '../domain/live_camera_source.dart';
import 'frame_stability_detector.dart';

enum LiveOcrStatus {
  ready,
  waitingForStillCamera,
  reading,
  showing,
  noText,
  error,
}

/// Điều khiển phiên quét chữ trực tiếp theo luồng chủ động:
/// mở ở trạng thái [LiveOcrStatus.ready] để người dùng canh khung và lấy nét,
/// chỉ quét một lần khi gọi [beginScan] và chờ máy đứng yên, rồi dừng hẳn sau kết quả
/// cho tới khi người dùng gọi [resetToFraming].
///
/// Lỗi luồng khung hình là vĩnh viễn: sau đó không quét, [beginScan] và [resetToFraming]
/// không khôi phục, muốn tiếp tục phải tạo controller mới. Khung sai độ dài khi đang chờ
/// quét là lỗi tạm: khung đúng kế tiếp xoá lỗi.
final class LiveOcrController extends ChangeNotifier {
  LiveOcrController({required this.camera, required this.recognizer});

  final LiveCameraSource camera;

  final PhotoTextRecognizer recognizer;

  final FrameStabilityDetector _detector = FrameStabilityDetector();

  StreamSubscription<LumaFrame>? _subscription;
  Future<void>? _disposeFuture;
  bool _started = false;
  bool _disposed = false;
  bool _scanning = false;
  bool _streamFailed = false;
  bool _frameFault = false;
  bool _notifierDisposed = false;

  LiveOcrStatus _status = LiveOcrStatus.ready;
  String _text = '';
  Object? _error;

  LiveOcrStatus get status => _status;

  /// Kết quả nhận dạng gần nhất có nội dung; rỗng khi ở trạng thái canh khung hoặc chưa có chữ.
  String get text => _text;

  /// Lỗi của lần quét gần nhất, null nếu chưa lỗi hoặc đã đặt lại.
  Object? get error => _error;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    _subscription = camera.frames.listen(_onFrame, onError: _onFrameError);
  }

  /// Bắt đầu một lần quét mới từ trạng thái canh khung [LiveOcrStatus.ready].
  /// Đặt lại bộ đếm đứng yên để tránh chụp ngay tại khoảnh khắc người dùng chạm nút.
  void beginScan() {
    if (_disposed ||
        _streamFailed ||
        _scanning ||
        _status != LiveOcrStatus.ready) {
      return;
    }
    _detector.resetStability();
    _frameFault = false;
    _update(() {
      _error = null;
      _status = LiveOcrStatus.waitingForStillCamera;
    });
  }

  /// Xoá kết quả/lỗi hiện tại và quay về trạng thái canh khung [LiveOcrStatus.ready].
  /// Không có tác dụng khi đang chụp/đọc hoặc luồng khung hình đã lỗi vĩnh viễn.
  void resetToFraming() {
    if (_disposed || _streamFailed || _scanning) return;
    _detector.resetStability();
    _frameFault = false;
    if (_status == LiveOcrStatus.ready && _text.isEmpty && _error == null) {
      return;
    }
    _update(() {
      _text = '';
      _error = null;
      _status = LiveOcrStatus.ready;
    });
  }

  /// Huỷ đăng ký khung hình và giải phóng camera. Gọi nhiều lần vẫn chỉ dispose một lần.
  Future<void> disposeController() => _disposeFuture ??= _dispose();

  /// Tương đương [disposeController] nhưng không chờ kết quả.
  /// Lỗi khi giải phóng camera sẽ thành lỗi không được bắt; dùng [disposeController] nếu cần bắt lỗi.
  @override
  void dispose() {
    unawaited(disposeController());
    if (!_notifierDisposed) {
      _notifierDisposed = true;
      super.dispose();
    }
  }

  Future<void> _dispose() async {
    _disposed = true;
    try {
      await _subscription?.cancel();
      await camera.dispose();
    } finally {
      if (!_notifierDisposed) {
        _notifierDisposed = true;
        super.dispose();
      }
    }
  }

  void _onFrame(LumaFrame frame) {
    // Luồng đã lỗi là vĩnh viễn: không xử lý khung nào nữa, không ghi status.
    if (_disposed || _streamFailed) return;
    if (_status != LiveOcrStatus.waitingForStillCamera &&
        !(_frameFault && !_scanning)) {
      return;
    }
    try {
      _detector.addFrame(frame);
    } catch (error) {
      // Khung sai độ dài là lỗi tạm của nguồn camera; báo lỗi, khung đúng kế tiếp sẽ xoá.
      _frameFault = true;
      _fail(error);
      return;
    }
    if (_frameFault && !_scanning) {
      _frameFault = false;
      if (_status == LiveOcrStatus.error) {
        _update(() {
          _error = null;
          _status = LiveOcrStatus.waitingForStillCamera;
        });
      }
    }
    if (!_scanning && _detector.isStable) {
      unawaited(_scan());
    }
  }

  /// Lỗi của luồng khung hình được coi là bền: luồng có thể đã chết, nên
  /// kết quả quét đang chạy không được ghi đè trạng thái lỗi này.
  void _onFrameError(Object error, StackTrace stack) {
    if (_disposed) return;
    _streamFailed = true;
    _fail(error);
  }

  void _fail(Object error) {
    _update(() {
      _error = error;
      _status = LiveOcrStatus.error;
    });
  }

  Future<void> _scan() async {
    _scanning = true;
    _setStatus(LiveOcrStatus.reading);
    try {
      final path = await camera.capture();
      // Đã huỷ trong lúc chờ chụp: không OCR trên camera đã giải phóng.
      if (_disposed) return;
      final result = await recognizer.recognize(path);
      if (_disposed) return;
      _update(() {
        // Khi luồng khung hình đã lỗi, giữ nguyên status và error của lỗi đó.
        if (!_streamFailed) {
          _error = null;
          if (result.trim().isNotEmpty) {
            _text = result;
            _status = LiveOcrStatus.showing;
          } else {
            _text = '';
            _status = LiveOcrStatus.noText;
          }
        }
      });
    } catch (e) {
      if (_disposed || _streamFailed) return;
      _fail(e);
    } finally {
      _scanning = false;
      // Lỗi khung đã được thay bằng kết quả hoặc lỗi của lần quét này.
      _frameFault = false;
    }
  }

  void _setStatus(LiveOcrStatus status) {
    if (_status == status) return;
    _update(() => _status = status);
  }

  void _update(void Function() change) {
    change();
    if (!_disposed) notifyListeners();
  }
}
