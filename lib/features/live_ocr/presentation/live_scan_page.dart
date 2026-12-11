import 'dart:async';
import 'dart:math' as math;

// Lỗi đang báo là deprecation của 'package:flutter/material.dart' (cùng kết quả với các file lib, nằm trong cơ sở 16 cảnh báo của analyze).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../recognition/domain/photo_text_recognizer.dart';
import '../../translation/application/translation_session.dart';
import '../../translation/domain/text_translator.dart';
import '../../translation/presentation/translation_views.dart';
import '../application/live_ocr_controller.dart';
import '../data/camera_live_source.dart';
import '../domain/live_camera_source.dart';

/// Mở màn quét trực tiếp và trả văn bản người dùng chọn bằng "Dùng văn bản này".
/// Trả `null` khi người dùng quay lại mà không chọn.
///
/// [cameraFactory] mặc định dựng [CameraLiveSource]; test truyền nguồn giả.
/// [translator] nếu có thì màn hiện công tắc "Dịch sang tiếng Anh"; null thì không hiện.
Future<String?> showLiveScanPage(
  BuildContext context, {
  required PhotoTextRecognizer recognizer,
  LiveCameraSource Function()? cameraFactory,
  TextTranslator? translator,
}) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute<String>(
      builder: (_) => LiveScanPage(
        recognizer: recognizer,
        cameraFactory: cameraFactory,
        translator: translator,
      ),
    ),
  );
}

/// Màn camera quét chữ trực tiếp: canh khung, chạm lấy nét, bấm bắt đầu quét
/// và hiển thị kết quả nổi bật ở trung tâm màn hình.
class LiveScanPage extends StatefulWidget {
  const LiveScanPage({
    required this.recognizer,
    this.cameraFactory,
    this.translator,
    @visibleForTesting this.now,
    super.key,
  });

  final PhotoTextRecognizer recognizer;

  final LiveCameraSource Function()? cameraFactory;

  /// Bộ dịch cho công tắc "Dịch sang tiếng Anh"; null thì màn không có công tắc.
  final TextTranslator? translator;

  /// Giữ lại chữ ký test tùy chọn; luồng chủ động mới không phụ thuộc bộ đếm thời gian.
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
  bool _reopening = false;
  bool _closed = false;

  Offset? _focusIndicatorOffset;
  Timer? _focusIndicatorTimer;

  /// Công tắc dịch và kết quả dịch của văn bản đang hiện; null khi không có translator.
  TranslationSession? _translation;

  @override
  void initState() {
    super.initState();
    final translator = widget.translator;
    if (translator != null) {
      _translation = TranslationSession(translator: translator);
    }
    WidgetsBinding.instance.addObserver(this);
    _openCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _closed = true;
    _clearFocusIndicator();
    _translation?.dispose();
    unawaited(_release());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _paused = false;
        // Lỗi quyền hoặc không có camera không tự mở lại: chỉ "Thử lại" mới dựng camera.
        if (!_hasPermanentFailure &&
            (_controller == null || _cameraFailure != null)) {
          unawaited(_reopen());
        }
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _paused = true;
        if (_controller != null) {
          unawaited(_release());
          if (mounted) setState(() {});
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        // inactive xảy ra khi có hộp thoại quyền hoặc lớp phủ hệ thống: không giải phóng camera.
        break;
    }
  }

  bool get _hasPermanentFailure => _cameraFailure is LiveCameraUnavailable;

  void _clearFocusIndicator() {
    _focusIndicatorTimer?.cancel();
    _focusIndicatorTimer = null;
    _focusIndicatorOffset = null;
  }

  void _openCamera() {
    if (_closed || _closing || _paused || _controller != null) return;
    _cameraFailure = null;
    _translation?.textChanged('');
    final LiveCameraSource camera;
    try {
      final build = widget.cameraFactory ?? (() => CameraLiveSource());
      camera = build();
    } catch (error) {
      _cameraFailure = error;
      return;
    }
    _camera = camera;
    _watchOpening(camera);
    final controller = LiveOcrController(
      camera: _ObservedCamera(
        camera,
        (error) => _onCameraStreamError(camera, error),
      ),
      recognizer: widget.recognizer,
    )..addListener(_onControllerChanged);
    _controller = controller;
    controller.start();
  }

  /// Giải phóng controller và camera hiện có; các lần gọi chờ nhau theo thứ tự.
  Future<void> _release() {
    _clearFocusIndicator();
    _translation?.textChanged('');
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

  /// Dựng lại camera. Bỏ qua nếu đã có camera đang chạy (lần bấm thứ hai khi
  /// khung hình chưa đổi) hoặc đang có lần dựng lại khác; nếu không sẽ giải phóng camera vừa mở.
  Future<void> _reopen() async {
    if (_reopening || (_controller != null && _cameraFailure == null)) return;
    _reopening = true;
    try {
      await _release();
      if (!mounted || _closed || _paused) return;
      setState(_openCamera);
    } finally {
      _reopening = false;
    }
  }

  /// Theo dõi việc mở camera, kể cả khi đã giải phóng trong lúc đang mở (ví dụ app xuống nền rồi quyền bị từ chối).
  void _watchOpening(LiveCameraSource camera) {
    // Dart không thăng cấp kiểu sang giao của hai interface, nên bắt bằng pattern để có LiveCameraOpening.
    if (camera case final LiveCameraOpening opening) {
      unawaited(
        opening.opened.then<void>(
          (_) => _onCameraOpened(camera),
          onError: (Object error) => _onCameraOpenFailed(camera, error),
        ),
      );
    }
  }

  void _onCameraOpened(LiveCameraSource camera) {
    if (_closed || _closing || !mounted || !identical(camera, _camera)) {
      return;
    }
    setState(() {});
  }

  void _onCameraOpenFailed(LiveCameraSource camera, Object error) {
    if (_closed || _closing || !mounted) return;
    // Lỗi của camera đã được thay bằng camera mới thì bỏ qua.
    final current = _camera;
    if (current != null && !identical(current, camera)) return;
    setState(() => _cameraFailure = error);
  }

  void _onCameraStreamError(LiveCameraSource camera, Object error) {
    if (_closed || !identical(camera, _camera)) return;
    setState(() => _cameraFailure = error);
  }

  void _onControllerChanged() {
    final controller = _controller;
    if (controller != null && controller.status != LiveOcrStatus.ready) {
      _clearFocusIndicator();
    }
    _translation?.textChanged(controller?.text ?? '');
    if (mounted && !_closed) setState(() {});
  }

  void _onPreviewTapUp(TapUpDetails details, Size size) {
    if (_closed || _closing || size.width <= 0 || size.height <= 0) return;
    final nx = (details.localPosition.dx / size.width).clamp(0.0, 1.0);
    final ny = (details.localPosition.dy / size.height).clamp(0.0, 1.0);
    if (_camera case final LiveCameraFocusable focusable) {
      unawaited(focusable.focusAt(nx, ny));
    }
    _focusIndicatorTimer?.cancel();
    setState(() => _focusIndicatorOffset = details.localPosition);
    _focusIndicatorTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted && !_closed) {
        setState(() => _focusIndicatorOffset = null);
      }
    });
  }

  /// Đóng màn ngay; camera được giải phóng ở nền, không chờ trước khi pop.
  void _close([String? text]) {
    if (_closing) return;
    _closing = true;
    _clearFocusIndicator();
    unawaited(_release());
    Navigator.of(context).pop(text);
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
    final status = controller?.status ?? LiveOcrStatus.ready;
    final text = controller?.text ?? '';
    final camera = _camera;
    final translation = _translation;
    final theme = Theme.of(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final showOverlay =
        status == LiveOcrStatus.showing ||
        status == LiveOcrStatus.noText ||
        status == LiveOcrStatus.error;
    final focusOffset = _focusIndicatorOffset;

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) => GestureDetector(
              key: const ValueKey('live-preview'),
              behavior: HitTestBehavior.opaque,
              onTapUp: status == LiveOcrStatus.ready
                  ? (details) => _onPreviewTapUp(details, constraints.biggest)
                  : null,
              child: ClipRect(
                child: switch (camera) {
                  final LiveCameraPreview preview => Center(
                    child: preview.buildPreview(),
                  ),
                  _ => const SizedBox.expand(),
                },
              ),
            ),
          ),
        ),
        if (focusOffset != null && status == LiveOcrStatus.ready)
          Positioned(
            left: focusOffset.dx - 32,
            top: focusOffset.dy - 32,
            child: IgnorePointer(
              child: Container(
                key: const ValueKey('live-focus-indicator'),
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.amberAccent, width: 2),
                ),
              ),
            ),
          ),
        if (showOverlay)
          const Positioned.fill(child: ColoredBox(color: Color(0xB3000000))),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!showOverlay) ...[
                  Align(
                    alignment: Alignment.topCenter,
                    child: IgnorePointer(
                      child: _buildGuidancePill(status, theme),
                    ),
                  ),
                  const Spacer(),
                ] else ...[
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        if (status == LiveOcrStatus.showing) {
                          final maxCardHeight = math.min(
                            screenHeight * 0.62,
                            constraints.maxHeight,
                          );
                          final minCardHeight = math.min(
                            screenHeight * 0.34,
                            maxCardHeight,
                          );
                          return Center(
                            child: _buildResultCard(
                              text: text,
                              translation: translation,
                              theme: theme,
                              minHeight: minCardHeight,
                              maxHeight: maxCardHeight,
                            ),
                          );
                        }
                        return Center(
                          child: _buildNoticeCard(status: status, theme: theme),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                _buildBottomAction(controller, status, text),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGuidancePill(LiveOcrStatus status, ThemeData theme) {
    final busy =
        status == LiveOcrStatus.waitingForStillCamera ||
        status == LiveOcrStatus.reading;
    final label = switch (status) {
      LiveOcrStatus.ready => 'Chạm để lấy nét, rồi bấm Bắt đầu quét',
      LiveOcrStatus.waitingForStillCamera => 'Giữ yên máy để quét…',
      LiveOcrStatus.reading => 'Đang đọc…',
      LiveOcrStatus.showing ||
      LiveOcrStatus.noText ||
      LiveOcrStatus.error => '',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xB3111827),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy) ...[
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard({
    required String text,
    required TranslationSession? translation,
    required ThemeData theme,
    required double minHeight,
    required double maxHeight,
  }) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: double.infinity,
        minHeight: minHeight,
        maxHeight: maxHeight,
      ),
      child: Material(
        key: const ValueKey('live-result-card'),
        color: Colors.white,
        elevation: 12,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'KẾT QUẢ QUÉT',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
              const Divider(height: 20),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SelectableText(
                        text,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontSize: 23,
                          height: 1.5,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      if (translation != null)
                        TranslationResultView(
                          session: translation,
                          color: const Color(0xFF1E293B),
                          mutedColor: const Color(0xFF475569),
                        ),
                    ],
                  ),
                ),
              ),
              if (translation != null) ...[
                const Divider(height: 16),
                TranslationSwitch(session: translation),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoticeCard({
    required LiveOcrStatus status,
    required ThemeData theme,
  }) {
    final isNoText = status == LiveOcrStatus.noText;
    final message = isNoText
        ? 'Chưa thấy chữ trong ảnh. Hãy canh nét rồi quét lại.'
        : 'Không đọc được lần này. Hãy thử quét lại.';
    return Material(
      key: const ValueKey('live-notice-card'),
      color: Colors.white,
      elevation: 8,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isNoText ? Icons.text_snippet_outlined : Icons.error_outline,
              size: 36,
              color: isNoText
                  ? const Color(0xFFD97706)
                  : const Color(0xFFDC2626),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomAction(
    LiveOcrController? controller,
    LiveOcrStatus status,
    String text,
  ) {
    return switch (status) {
      LiveOcrStatus.ready => SizedBox(
        height: 52,
        width: double.infinity,
        child: FilledButton(
          onPressed: controller == null ? null : () => controller.beginScan(),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.center_focus_strong),
              SizedBox(width: 8),
              Text('Bắt đầu quét'),
            ],
          ),
        ),
      ),
      LiveOcrStatus.waitingForStillCamera ||
      LiveOcrStatus.reading => const SizedBox(
        height: 52,
        width: double.infinity,
        child: FilledButton(onPressed: null, child: Text('Đang quét…')),
      ),
      LiveOcrStatus.showing => Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 52,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                ),
                onPressed: () => controller?.resetToFraming(),
                child: const Text('Quét lại'),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: () => _close(text),
                child: const Text('Dùng văn bản này'),
              ),
            ),
          ),
        ],
      ),
      LiveOcrStatus.noText || LiveOcrStatus.error => SizedBox(
        height: 52,
        width: double.infinity,
        child: FilledButton(
          onPressed: () => controller?.resetToFraming(),
          child: const Text('Quét lại'),
        ),
      ),
    };
  }

  Widget _buildFailure(Object failure) {
    final String message;
    if (failure is LiveCameraUnavailable) {
      message = switch (failure.kind) {
        LiveCameraUnavailableKind.permissionDenied =>
          'Chưa cấp quyền camera. Hãy cấp quyền trong Cài đặt rồi thử lại.',
        LiveCameraUnavailableKind.noCamera => 'Thiết bị không có camera.',
      };
    } else {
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
            FilledButton(
              onPressed: () => unawaited(_reopen()),
              child: const Text('Thử lại'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => _close(),
              child: const Text('Quay lại'),
            ),
          ],
        ),
      ),
    );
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
