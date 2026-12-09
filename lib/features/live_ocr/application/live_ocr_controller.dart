import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../recognition/domain/photo_text_recognizer.dart';
import '../domain/live_camera_source.dart';
import 'frame_stability_detector.dart';

enum LiveOcrStatus {
  starting,
  waitingForStillCamera,
  reading,
  showing,
  paused,
  error,
}

/// Quét chữ từ luồng camera khi máy đứng yên và cảnh đã đổi.
///
/// Chỉ một lần chụp và nhận dạng chạy tại một thời điểm, không xếp hàng.
/// Sau [idlePause] không đổi cảnh thì tạm dừng cho tới khi cảnh đổi hoặc [resume].
///
/// Lỗi luồng khung hình là vĩnh viễn: sau đó không quét, [resume] không khôi phục,
/// muốn tiếp tục phải tạo controller mới. Khung sai độ dài là lỗi tạm: khung đúng kế tiếp xoá lỗi.
final class LiveOcrController extends ChangeNotifier {
  LiveOcrController({
    required this.camera,
    required this.recognizer,
    this.minInterval = const Duration(milliseconds: 1500),
    this.idlePause = const Duration(seconds: 30),
    this.now = DateTime.now,
  });

  final LiveCameraSource camera;

  final PhotoTextRecognizer recognizer;

  /// Khoảng tối thiểu giữa hai lần bắt đầu quét.
  final Duration minInterval;

  /// Thời gian không đổi cảnh và không quét thì tạm dừng.
  final Duration idlePause;

  /// Đồng hồ, tiêm vào để kiểm thử.
  final DateTime Function() now;

  final FrameStabilityDetector _detector = FrameStabilityDetector();

  StreamSubscription<LumaFrame>? _subscription;
  Future<void>? _disposeFuture;
  bool _started = false;
  bool _disposed = false;
  bool _scanning = false;
  bool _streamFailed = false;
  bool _frameFault = false;
  bool _notifierDisposed = false;
  bool _forceNextScan = false;
  DateTime? _lastScanStart;
  late DateTime _lastActivity;

  LiveOcrStatus _status = LiveOcrStatus.starting;
  String _text = '';
  Object? _error;

  LiveOcrStatus get status => _status;

  /// Kết quả nhận dạng gần nhất có nội dung.
  String get text => _text;

  /// Lỗi của lần quét gần nhất, null nếu lần đó thành công.
  Object? get error => _error;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    _lastActivity = now();
    _subscription = camera.frames.listen(_onFrame, onError: _onFrameError);
  }

  /// Quét lại ở khung đứng yên kế tiếp, dù cảnh không đổi.
  /// Không khôi phục được khi luồng khung hình đã lỗi (lỗi vĩnh viễn): khi đó không làm gì.
  void resume() {
    if (_disposed || _streamFailed) return;
    _forceNextScan = true;
    _lastActivity = now();
    if (_status == LiveOcrStatus.paused) {
      _setStatus(LiveOcrStatus.waitingForStillCamera);
    }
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
          _status = _text.trim().isNotEmpty
              ? LiveOcrStatus.showing
              : LiveOcrStatus.waitingForStillCamera;
        });
      }
    }
    final at = now();
    if (_status == LiveOcrStatus.starting) {
      _setStatus(LiveOcrStatus.waitingForStillCamera);
    }

    final stable = _detector.isStable;
    final changed = _detector.changedSinceCapture;
    if (!stable || changed) _lastActivity = at;

    if (_status == LiveOcrStatus.paused) {
      if (!(stable && changed)) return;
      _setStatus(LiveOcrStatus.waitingForStillCamera);
    }
    if (_scanning) return;

    if (stable && (changed || _forceNextScan)) {
      final last = _lastScanStart;
      // Nếu chưa đủ minInterval thì bỏ qua và thử lại ở khung sau.
      if (last == null || at.difference(last) >= minInterval) {
        unawaited(_scan(at));
      }
      return;
    }

    final idle = at.difference(_lastActivity) >= idlePause;
    if (idle &&
        (_status == LiveOcrStatus.waitingForStillCamera ||
            _status == LiveOcrStatus.showing)) {
      _setStatus(LiveOcrStatus.paused);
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

  Future<void> _scan(DateTime startedAt) async {
    _scanning = true;
    _forceNextScan = false;
    _lastScanStart = startedAt;
    _lastActivity = startedAt;
    // Mốc so sánh là khung tại thời điểm chụp, nên đặt trước khi chờ capture.
    _detector.markCaptured();
    _setStatus(LiveOcrStatus.reading);
    try {
      final path = await camera.capture();
      // Đã huỷ trong lúc chờ chụp: không OCR trên camera đã giải phóng.
      if (_disposed) return;
      final result = await recognizer.recognize(path);
      if (_disposed) return;
      _update(() {
        if (result.trim().isNotEmpty) _text = result;
        // Khi luồng khung hình đã lỗi, giữ nguyên status và error của lỗi đó.
        if (!_streamFailed) {
          _error = null;
          _status = _text.trim().isNotEmpty
              ? LiveOcrStatus.showing
              : LiveOcrStatus.waitingForStillCamera;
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
