import 'dart:async';

// Project-wide Flutter material-package deprecation; suppressed here so the analyze baseline stays 16.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../recognition/domain/photo_text_recognizer.dart';
import '../application/live_ocr_controller.dart';
import '../data/camera_live_source.dart';
import '../domain/live_camera_source.dart';

/// Mở màn quét trực tiếp và trả văn bản người dùng chọn bằng "Dùng văn bản này".
/// Trả `null` khi người dùng quay lại mà không chọn.
///
/// [cameraFactory] mặc định dựng [CameraLiveSource]; test truyền nguồn giả.
Future<String?> showLiveScanPage(
  BuildContext context, {
  required PhotoTextRecognizer recognizer,
  LiveCameraSource Function()? cameraFactory,
}) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute<String>(
      builder: (_) =>
          LiveScanPage(recognizer: recognizer, cameraFactory: cameraFactory),
    ),
  );
}

/// Màn camera quét chữ trực tiếp: xem trước, khung kết quả ở cạnh dưới.
class LiveScanPage extends StatefulWidget {
  const LiveScanPage({
    required this.recognizer,
    this.cameraFactory,
    @visibleForTesting this.now,
    super.key,
  });

  final PhotoTextRecognizer recognizer;

  final LiveCameraSource Function()? cameraFactory;

  /// Đồng hồ của controller, chỉ để test điều khiển khoảng cách giữa các lần quét.
  @visibleForTesting
  final DateTime Function()? now;

  @override
  State<LiveScanPage> createState() => _LiveScanPageState();
}

final class _LiveScanPageState extends State<LiveScanPage>
    with WidgetsBindingObserver {
  LiveCameraSource? _camera;
  LiveOcrController? _controller;

  /// Lỗi làm hỏng camera (không phải lỗi của một lần quét); khi có, hiện màn thông báo.
  Object? _cameraFailure;
  Future<void> _releasing = Future<void>.value();
  bool _paused = false;
  bool _closing = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _openCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _closed = true;
    unawaited(_release());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _paused = false;
      if (_controller == null || _cameraFailure != null) {
        unawaited(_reopen());
      }
      return;
    }
    // inactive và hidden cũng giải phóng: hộp thoại quyền camera làm app inactive.
    _paused = true;
    if (_controller != null) {
      unawaited(_release());
      if (mounted) setState(() {});
    }
  }

  void _openCamera() {
    if (_closed || _closing || _paused || _controller != null) return;
    _cameraFailure = null;
    final LiveCameraSource camera;
    try {
      final build = widget.cameraFactory ?? (() => CameraLiveSource());
      camera = build();
    } catch (error) {
      _cameraFailure = error;
      return;
    }
    _camera = camera;
    final controller = LiveOcrController(
      camera: _ObservedCamera(
        camera,
        (error) => _onCameraStreamError(camera, error),
      ),
      recognizer: widget.recognizer,
      now: widget.now ?? DateTime.now,
    )..addListener(_onControllerChanged);
    _controller = controller;
    controller.start();
  }

  /// Giải phóng controller và camera hiện có; các lần gọi chờ nhau theo thứ tự.
  Future<void> _release() {
    final controller = _controller;
    _controller = null;
    _camera = null;
    if (controller != null) {
      controller.removeListener(_onControllerChanged);
      _releasing = _releasing
          .then<void>((_) => controller.disposeController())
          .catchError((Object _) {});
    }
    return _releasing;
  }

  Future<void> _reopen() async {
    await _release();
    if (!mounted || _closed || _paused) return;
    setState(_openCamera);
  }

  void _onCameraStreamError(LiveCameraSource camera, Object error) {
    if (_closed || !identical(camera, _camera)) return;
    setState(() => _cameraFailure = error);
  }

  void _onControllerChanged() {
    if (mounted && !_closed) setState(() {});
  }

  Future<void> _close([String? text]) async {
    if (_closing) return;
    _closing = true;
    await _release();
    if (mounted) Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final failure = _cameraFailure;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Quét trực tiếp'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Quay lại',
          onPressed: () => _close(),
        ),
      ),
      body: failure != null ? _buildFailure(failure) : _buildScanner(),
    );
  }

  Widget _buildScanner() {
    final controller = _controller;
    final status = controller?.status ?? LiveOcrStatus.starting;
    final text = controller?.text ?? '';
    final hasText = text.trim().isNotEmpty;
    final camera = _camera;
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: status == LiveOcrStatus.paused
                ? () => controller?.resume()
                : null,
            child: ClipRect(
              child: camera is CameraLiveSource
                  ? Center(child: camera.buildPreview())
                  : const SizedBox.expand(),
            ),
          ),
        ),
        Container(
          width: double.infinity,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.4,
          ),
          color: const Color(0xFF111827),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _statusLabel(status),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFFD1D5DB),
                ),
              ),
              const SizedBox(height: 8),
              if (hasText)
                Flexible(
                  child: SingleChildScrollView(
                    child: SelectableText(
                      text,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: hasText ? () => _close(text) : null,
                child: const Text('Dùng văn bản này'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFailure(Object failure) {
    final String message;
    final bool canRetry;
    if (failure is LiveCameraUnavailable) {
      canRetry = false;
      message = switch (failure.kind) {
        LiveCameraUnavailableKind.permissionDenied =>
          'Chưa cấp quyền camera. Hãy cấp quyền trong Cài đặt rồi thử lại.',
        LiveCameraUnavailableKind.noCamera => 'Thiết bị không có camera.',
      };
    } else {
      canRetry = true;
      message = 'Camera gặp lỗi, chưa quét được.';
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_outlined,
              color: Colors.white70,
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            const SizedBox(height: 24),
            if (canRetry) ...[
              FilledButton(
                onPressed: () => unawaited(_reopen()),
                child: const Text('Thử lại'),
              ),
              const SizedBox(height: 12),
            ],
            OutlinedButton(
              onPressed: () => _close(),
              child: const Text('Quay lại'),
            ),
          ],
        ),
      ),
    );
  }

  static String _statusLabel(LiveOcrStatus status) {
    return switch (status) {
      LiveOcrStatus.starting ||
      LiveOcrStatus.waitingForStillCamera => 'Giữ yên máy để quét',
      LiveOcrStatus.reading => 'Đang đọc…',
      LiveOcrStatus.showing => '',
      LiveOcrStatus.paused => 'Đã tạm dừng, chạm để quét tiếp',
      LiveOcrStatus.error => 'Không đọc được lần này',
    };
  }
}

/// Bọc nguồn camera để biết khi luồng khung hình báo lỗi (lỗi làm hỏng camera).
final class _ObservedCamera implements LiveCameraSource {
  _ObservedCamera(this._inner, this._onStreamError);

  final LiveCameraSource _inner;
  final void Function(Object error) _onStreamError;

  @override
  Stream<LumaFrame> get frames => _inner.frames.transform(
    StreamTransformer<LumaFrame, LumaFrame>.fromHandlers(
      handleError: (error, stack, sink) {
        _onStreamError(error);
        sink.addError(error, stack);
      },
    ),
  );

  @override
  Future<String> capture() => _inner.capture();

  @override
  Future<void> dispose() => _inner.dispose();
}
