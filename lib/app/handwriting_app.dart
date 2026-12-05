import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/recognition/domain/photo_text_recognizer.dart';
import '../features/spelling/application/spelling_session_controller.dart';
import '../features/spelling/domain/spelling_corrector.dart';
import 'spelling_text_editing_controller.dart';

class HandwritingApp extends StatelessWidget {
  const HandwritingApp({
    required this.photos,
    required this.recognizer,
    required this.corrector,
    super.key,
  });

  final PhotoSource photos;
  final PhotoTextRecognizer recognizer;
  final SpellingCorrector corrector;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OCR chữ viết tay tiếng Việt',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF116358)),
      home: _OcrPage(
        photos: photos,
        recognizer: recognizer,
        corrector: corrector,
      ),
    );
  }
}

class _OcrPage extends StatefulWidget {
  const _OcrPage({
    required this.photos,
    required this.recognizer,
    required this.corrector,
  });

  final PhotoSource photos;
  final PhotoTextRecognizer recognizer;
  final SpellingCorrector corrector;

  @override
  State<_OcrPage> createState() => _OcrPageState();
}

class _OcrPageState extends State<_OcrPage> {
  final _text = SpellingTextEditingController();
  late final SpellingSessionController _session = SpellingSessionController(
    corrector: widget.corrector,
  );
  String? _original;
  String? _ocrNotice;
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
    _lastActive = active;
    _syncingController = true;
    try {
      _text.updateSuggestions(_session.suggestions, active: active);
    } finally {
      _syncingController = false;
    }
  }

  static bool _sameSpan(SpellingSuggestion? a, SpellingSuggestion? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    return a.start == b.start &&
        a.end == b.end &&
        a.replacement == b.replacement;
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
      final text = await widget.recognizer.recognize(path);
      if (!mounted) {
        return;
      }
      if (text.trim().isEmpty) {
        setState(
          () => _ocrNotice = 'Chưa thấy chữ trong ảnh. Hãy chụp rõ hơn.',
        );
        return;
      }

      _session.reset();
      _text.text = text;
      setState(() => _original = text);
      await _session.checkNow(text);
    } catch (_) {
      if (mounted) {
        setState(() => _ocrNotice = errorMessage);
      }
    } finally {
      if (mounted) {
        setState(() => _ocrBusy = false);
      }
    }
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
    final canUseText = !_ocrBusy && _text.text.trim().isNotEmpty;
    final suggestions = _session.suggestions;
    final active = _session.suggestionAtCursor(_text.selection);
    final notice = _ocrNotice ?? _session.notice;

    return Scaffold(
      appBar: AppBar(title: const Text('OCR chữ viết tay tiếng Việt')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton.icon(
              onPressed: _ocrBusy
                  ? null
                  : () => _readPhoto(widget.photos.takePhoto),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Chụp ảnh chữ viết tay'),
            ),
            if (_ocrBusy || _session.isChecking)
              const LinearProgressIndicator(),
            const SizedBox(height: 16),
            TextField(
              controller: _text,
              readOnly: _ocrBusy,
              minLines: 4,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: 'Văn bản có thể chỉnh sửa',
                border: OutlineInputBorder(),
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
                active.end <= _text.text.length) ...[
              const SizedBox(height: 8),
              Card.outlined(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_text.text.substring(active.start, active.end)} → ${active.replacement}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        onPressed: _ocrBusy
                            ? null
                            : () =>
                                  _session.ignoreSuggestion(active, _text.text),
                        child: const Text('Bỏ qua'),
                      ),
                      FilledButton.tonal(
                        onPressed: _ocrBusy
                            ? null
                            : () => _applySuggestion(active),
                        child: const Text('Áp dụng'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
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
            if (notice != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(notice),
              ),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Gợi ý chính tả',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Wrap(
                spacing: 8,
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
            if (_original case final original?)
              ExpansionTile(
                title: const Text('Văn bản OCR gốc'),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SelectableText(original),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
