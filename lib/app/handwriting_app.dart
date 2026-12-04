import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/recognition/domain/photo_text_recognizer.dart';
import '../features/spelling/domain/spelling_corrector.dart';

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
  final _text = TextEditingController();
  String? _original;
  String? _notice;
  var _suggestions = <SpellingSuggestion>[];
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _readPhoto(widget.photos.recoverPhoto);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _readPhoto(Future<String?> Function() getPath) async {
    setState(() {
      _busy = true;
      _notice = null;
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
        setState(() => _notice = 'Chưa thấy chữ trong ảnh. Hãy chụp rõ hơn.');
        return;
      }

      _text.text = text;
      setState(() {
        _original = text;
        _suggestions = [];
      });
      await _loadSuggestions();
    } catch (_) {
      if (mounted) {
        setState(() => _notice = errorMessage);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _checkSpelling() async {
    setState(() {
      _busy = true;
      _notice = null;
      _suggestions = [];
    });
    try {
      await _loadSuggestions();
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _loadSuggestions() async {
    final text = _text.text;
    try {
      final suggestions = await widget.corrector.suggest(text);
      if (!mounted || text != _text.text) {
        return;
      }
      setState(() {
        _suggestions = suggestions;
        _notice = suggestions.isEmpty
            ? 'Chưa tìm thấy lỗi trong các cụm từ đã hỗ trợ.'
            : null;
      });
    } catch (_) {
      if (mounted && text == _text.text) {
        setState(() => _notice = 'Không kiểm tra được chính tả. Hãy thử lại.');
      }
    }
  }

  void _applySuggestion(SpellingSuggestion suggestion) {
    _text.value = TextEditingValue(
      text: _text.text.replaceRange(
        suggestion.start,
        suggestion.end,
        suggestion.replacement,
      ),
      selection: TextSelection.collapsed(
        offset: suggestion.start + suggestion.replacement.length,
      ),
    );
    _checkSpelling();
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
    final canUseText = !_busy && _text.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('OCR chữ viết tay tiếng Việt')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _readPhoto(widget.photos.takePhoto),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Chụp ảnh chữ viết tay'),
            ),
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 16),
            TextField(
              controller: _text,
              readOnly: _busy,
              minLines: 4,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: 'Văn bản có thể chỉnh sửa',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {
                _suggestions = [];
                _notice = null;
              }),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: canUseText ? _checkSpelling : null,
                  child: const Text('Kiểm tra chính tả'),
                ),
                TextButton.icon(
                  onPressed: canUseText ? _copyText : null,
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('Sao chép'),
                ),
              ],
            ),
            if (_notice case final notice?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(notice),
              ),
            if (_suggestions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Gợi ý chính tả',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final suggestion in _suggestions)
                    ActionChip(
                      onPressed: _busy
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
