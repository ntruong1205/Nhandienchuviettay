import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/live_ocr/domain/live_camera_source.dart';
import '../features/live_ocr/presentation/live_scan_page.dart';
import '../features/recognition/data/serialized_photo_text_recognizer.dart';
import '../features/recognition/domain/photo_text_recognizer.dart';
import '../features/spelling/application/spelling_session_controller.dart';
import '../features/spelling/data/hybrid_offline_spelling_corrector.dart';
import '../features/spelling/domain/spelling_corrector.dart';
import '../features/translation/domain/text_translator.dart';
import 'spelling_text_editing_controller.dart';
import 'theme/app_theme.dart';
import 'widgets/active_suggestion_bar.dart';
import 'widgets/capture_mode_sheet.dart';
import 'widgets/notice_banner.dart';
import 'widgets/original_ocr_card.dart';
import 'widgets/scan_action_card.dart';
import 'widgets/status_pill.dart';

class HandwritingApp extends StatelessWidget {
  const HandwritingApp({
    required this.photos,
    required this.recognizer,
    required this.corrector,
    this.translator,
    super.key,
  });

  final PhotoSource photos;
  final PhotoTextRecognizer recognizer;
  final SpellingCorrector corrector;
  final TextTranslator? translator;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OCR chữ viết tay tiếng Việt',
      theme: AppTheme.light(),
      home: HandwritingOcrPage(
        photos: photos,
        recognizer: recognizer,
        corrector: corrector,
        translator: translator,
      ),
    );
  }
}

/// The OCR screen. It builds its own [Scaffold] but needs an ancestor
/// [MaterialApp], or one that provides [ScaffoldMessenger] and [Theme], because
/// the copy action calls `ScaffoldMessenger.of(context)`.
class HandwritingOcrPage extends StatefulWidget {
  const HandwritingOcrPage({
    required this.photos,
    required this.recognizer,
    required this.corrector,
    this.liveCameraFactory,
    this.translator,
    super.key,
  });

  final PhotoSource photos;
  final PhotoTextRecognizer recognizer;
  final SpellingCorrector corrector;

  /// Nguồn camera của màn quét trực tiếp; để null thì dùng camera thật. Chủ yếu dùng cho test.
  final LiveCameraSource Function()? liveCameraFactory;

  /// Bộ dịch cho công tắc "Dịch sang tiếng Anh" ở màn quét và ở thẻ văn bản gốc; null thì không có công tắc.
  final TextTranslator? translator;

  @override
  State<HandwritingOcrPage> createState() => _HandwritingOcrPageState();
}

class _HandwritingOcrPageState extends State<HandwritingOcrPage> {
  final _text = SpellingTextEditingController();
  final _suggestionBarKey = GlobalKey();
  late final SpellingSessionController _session = SpellingSessionController(
    corrector: widget.corrector,
  );
  // Mọi lần nhận dạng (chụp ảnh và quét trực tiếp) đi qua một hàng đợi để không chạy song song.
  late PhotoTextRecognizer _recognizer = SerializedPhotoTextRecognizer(
    widget.recognizer,
  );
  String? _original;
  // Ảnh của kết quả chụp hiện tại; null khi kết quả đến từ quét trực tiếp.
  String? _photoPath;
  String? _ocrNotice;
  NoticeTone _ocrNoticeTone = NoticeTone.warning;
  var _ocrBusy = false;
  SpellingSuggestion? _lastActive;
  var _syncingController = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
    _text.addListener(_onSelectionOrTextChanged);
    _readPhoto(widget.photos.recoverPhoto);
  }

  @override
  void didUpdateWidget(HandwritingOcrPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.recognizer, widget.recognizer)) {
      // Nhận dạng mới thì bọc lại; các lần đang chờ trên hàng đợi cũ vẫn chạy đến xong.
      _recognizer = SerializedPhotoTextRecognizer(widget.recognizer);
    }
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _text.removeListener(_onSelectionOrTextChanged);
    _session.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    _syncHighlights();
    if (mounted) {
      setState(() {});
    }
  }

  void _onSelectionOrTextChanged() {
    if (_syncingController) {
      return;
    }
    final active = _session.suggestionAtCursor(_text.selection);
    if (!_sameSpan(active, _lastActive)) {
      _syncHighlights();
      if (mounted) {
        setState(() {});
      }
    }
  }

  void _syncHighlights() {
    final active = _session.suggestionAtCursor(_text.selection);
    final activated = active != null && !_sameSpan(active, _lastActive);
    _lastActive = active;
    _syncingController = true;
    try {
      _text.updateSuggestions(_session.suggestions, active: active);
    } finally {
      _syncingController = false;
    }
    if (activated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = _suggestionBarKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 1.0,
            duration: const Duration(milliseconds: 150),
          );
        }
      });
    }
  }

  static bool _sameSpan(SpellingSuggestion? a, SpellingSuggestion? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    return a.start == b.start &&
        a.end == b.end &&
        a.replacement == b.replacement;
  }

  EngineStatus get _engineStatus {
    if (_session.isChecking) {
      return EngineStatus.checking;
    }
    if (widget.corrector case final HybridOfflineSpellingCorrector hybrid
        when !hybrid.isAiAvailable) {
      return EngineStatus.basicFallback;
    }
    return EngineStatus.aiOffline;
  }

  Future<void> _readPhoto(Future<String?> Function() getPath) async {
    setState(() {
      _ocrBusy = true;
      _ocrNotice = null;
    });

    var errorMessage = 'Không lấy được ảnh. Hãy thử chụp lại.';
    try {
      final path = await getPath();
      if (!mounted || path == null) {
        return;
      }

      errorMessage = 'Không nhận diện được ảnh. Hãy thử chụp lại.';
      final text = await _recognizer.recognize(path);
      if (!mounted) {
        return;
      }
      if (text.trim().isEmpty) {
        setState(() {
          _ocrNotice = 'Chưa thấy chữ trong ảnh. Hãy chụp rõ hơn.';
          _ocrNoticeTone = NoticeTone.warning;
        });
        return;
      }

      await _applyRecognizedText(text, photoPath: path);
    } catch (_) {
      if (mounted) {
        setState(() {
          _ocrNotice = errorMessage;
          _ocrNoticeTone = NoticeTone.error;
        });
      }
    } finally {
      if (mounted && _ocrBusy) {
        setState(() => _ocrBusy = false);
      }
    }
  }

  /// Nút camera: người dùng chọn chụp ảnh hoặc quét trực tiếp, rồi chạy đúng cách đó.
  /// Hai điểm gọi (nút camera và "Chụp lại") đều bị vô hiệu hóa khi đang OCR.
  Future<void> _chooseCapture() async {
    final mode = await showCaptureModeSheet(context);
    if (!mounted || mode == null) return;
    switch (mode) {
      case CaptureMode.capture:
        await _readPhoto(widget.photos.takePhoto);
      case CaptureMode.live:
        await _readLive();
    }
  }

  /// Quét trực tiếp: văn bản người dùng chọn ở màn quét đi vào cùng luồng sửa chính tả như ảnh chụp.
  Future<void> _readLive() async {
    final text = await showLiveScanPage(
      context,
      recognizer: _recognizer,
      cameraFactory: widget.liveCameraFactory,
      translator: widget.translator,
    );
    if (!mounted || text == null || text.trim().isEmpty) return;
    await _applyRecognizedText(text);
  }

  /// Phần sau khi có văn bản OCR, dùng chung cho chụp ảnh và quét trực tiếp:
  /// đặt văn bản vào ô chỉnh sửa, lưu bản OCR gốc rồi kiểm tra chính tả.
  /// [photoPath] chỉ truyền khi là ảnh chụp; quét trực tiếp để null nên không có ảnh.
  Future<void> _applyRecognizedText(String text, {String? photoPath}) async {
    _session.reset();
    _text.text = text;
    setState(() {
      _original = text;
      _photoPath = photoPath;
      _ocrNotice = null;
      _ocrBusy = false;
    });
    await _session.checkNow(text);
  }

  void _applySuggestion(SpellingSuggestion suggestion) {
    final applied = _session.applySuggestion(suggestion, _text.text);
    _text.value = TextEditingValue(
      text: applied.text,
      selection: TextSelection.collapsed(offset: applied.cursorOffset),
    );
    _session.checkNow(applied.text);
  }

  Future<void> _copyText() async {
    await Clipboard.setData(ClipboardData(text: _text.text));
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã sao chép văn bản.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = SpellingThemeColors.of(context);
    final theme = Theme.of(context);
    final canUseText = !_ocrBusy && _text.text.trim().isNotEmpty;
    final suggestions = _session.suggestions;
    final active = _session.suggestionAtCursor(_text.selection);
    final sessionNotice = _session.notice;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: const Text('OCR chữ viết tay'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: StatusPill(status: _engineStatus),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_ocrBusy)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: LinearProgressIndicator(minHeight: 3),
                ),
              ScanActionCard(
                busy: _ocrBusy,
                onScanPressed: () => _chooseCapture(),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    'Văn bản chỉnh sửa',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (suggestions.isNotEmpty)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.activeErrorFill,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        child: Text(
                          '${suggestions.length} lỗi',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.errorUnderline,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _text,
                style: AppTheme.editorTextStyle,
                readOnly: _ocrBusy,
                minLines: 4,
                maxLines: 10,
                scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 88),
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(
                  hintText: 'Văn bản sau khi quét sẽ hiện ở đây — hoặc gõ trực tiếp để kiểm tra chính tả realtime...',
                ),
                onChanged: (value) {
                  if (_ocrNotice != null) {
                    setState(() => _ocrNotice = null);
                  }
                  _session.onTextChanged(value);
                },
              ),
              if (active != null &&
                  active.start >= 0 &&
                  active.end <= _text.text.length)
                Padding(
                  key: ValueKey('${active.start}:${active.end}'),
                  padding: const EdgeInsets.only(top: 8),
                  child: ActiveSuggestionBar(
                    key: _suggestionBarKey,
                    originalText: _text.text.substring(
                      active.start,
                      active.end,
                    ),
                    replacement: active.replacement,
                    onApply: _ocrBusy ? null : () => _applySuggestion(active),
                    onIgnore: _ocrBusy
                        ? null
                        : () => _session.ignoreSuggestion(active, _text.text),
                  ),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: canUseText
                        ? () => _session.checkNow(_text.text)
                        : null,
                    child: const Text('Kiểm tra chính tả'),
                  ),
                  TextButton.icon(
                    onPressed: canUseText ? _copyText : null,
                    icon: const Icon(Icons.copy_outlined),
                    label: const Text('Sao chép'),
                  ),
                ],
              ),
              if (_ocrNotice case final ocrNotice?) ...[
                const SizedBox(height: 8),
                NoticeBanner(
                  message: ocrNotice,
                  tone: _ocrNoticeTone,
                  actionLabel: 'Chụp lại',
                  onAction: _ocrBusy ? null : () => _chooseCapture(),
                ),
              ] else if (sessionNotice != null) ...[
                const SizedBox(height: 8),
                NoticeBanner(
                  message: sessionNotice,
                  tone:
                      sessionNotice ==
                          'Chưa tìm thấy lỗi trong các cụm từ đã hỗ trợ.'
                      ? NoticeTone.success
                      : NoticeTone.error,
                ),
              ],
              if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Gợi ý chính tả', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final suggestion in suggestions)
                      if (suggestion.start >= 0 &&
                          suggestion.end <= _text.text.length)
                        ActionChip(
                          onPressed: _ocrBusy
                              ? null
                              : () => _applySuggestion(suggestion),
                          label: Text(
                            '${_text.text.substring(suggestion.start, suggestion.end)}'
                            ' → ${suggestion.replacement}',
                          ),
                        ),
                  ],
                ),
              ],
              if (_original case final original?) ...[
                const SizedBox(height: 12),
                OriginalOcrCard(
                  originalText: original,
                  imagePath: _photoPath,
                  translator: widget.translator,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
