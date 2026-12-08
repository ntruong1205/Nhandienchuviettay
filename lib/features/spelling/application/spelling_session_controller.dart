import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/hybrid_offline_spelling_corrector.dart';
import '../data/vietnamese_tokenizer.dart';
import '../domain/spelling_corrector.dart';

final class SpellingSessionController extends ChangeNotifier {
  SpellingSessionController({
    required this.corrector,
    this.debounce = const Duration(milliseconds: 350),
  });

  final SpellingCorrector corrector;
  final Duration debounce;

  Timer? _debounceTimer;
  int _requestSeq = 0;
  String _lastText = '';
  List<SpellingSuggestion> _suggestions = const [];
  bool _isChecking = false;
  String? _notice;
  bool _disposed = false;

  final Set<String> _sessionIgnored = <String>{};

  List<SpellingSuggestion> get suggestions =>
      UnmodifiableListView(_suggestions);

  bool get isChecking => _isChecking;

  String? get notice => _notice;

  SpellingSuggestion? suggestionAtCursor(TextSelection selection) {
    if (!selection.isValid || _suggestions.isEmpty) {
      return null;
    }
    if (selection.isCollapsed) {
      final offset = selection.baseOffset;
      for (final s in _suggestions) {
        if (offset >= s.start && offset <= s.end) {
          return s;
        }
      }
      return null;
    }
    for (final s in _suggestions) {
      if (s.start < selection.end && selection.start < s.end) {
        return s;
      }
    }
    return null;
  }

  void onTextChanged(String newText) {
    if (newText == _lastText) {
      return;
    }

    _suggestions = _shiftSuggestionsOnEdit(_suggestions, _lastText, newText);
    _lastText = newText;
    _notice = null;
    _isChecking = false;
    _requestSeq++;
    _debounceTimer?.cancel();

    if (newText.trim().isEmpty) {
      _suggestions = const [];
      _isChecking = false;
      notifyListeners();
      return;
    }

    notifyListeners();
    _debounceTimer = Timer(debounce, () {
      _runCheck(newText, thorough: false);
    });
  }

  Future<void> checkNow(String text) async {
    _debounceTimer?.cancel();
    if (text != _lastText) {
      _suggestions = const [];
    }
    _lastText = text;
    if (text.trim().isEmpty) {
      _requestSeq++;
      _suggestions = const [];
      _isChecking = false;
      _notice = null;
      notifyListeners();
      return;
    }
    await _runCheck(text, thorough: true);
  }

  ({String text, int cursorOffset}) applySuggestion(
    SpellingSuggestion suggestion,
    String currentText,
  ) {
    if (suggestion.start < 0 ||
        suggestion.end > currentText.length ||
        suggestion.start > suggestion.end) {
      return (text: currentText, cursorOffset: currentText.length);
    }

    final updated = currentText.replaceRange(
      suggestion.start,
      suggestion.end,
      suggestion.replacement,
    );
    final delta =
        suggestion.replacement.length - (suggestion.end - suggestion.start);
    final nextSuggestions = <SpellingSuggestion>[];
    for (final s in _suggestions) {
      if (s.start == suggestion.start && s.end == suggestion.end) {
        continue;
      }
      if (s.end <= suggestion.start) {
        nextSuggestions.add(s);
      } else if (s.start >= suggestion.end) {
        nextSuggestions.add(
          SpellingSuggestion(
            start: s.start + delta,
            end: s.end + delta,
            replacement: s.replacement,
          ),
        );
      }
    }

    _debounceTimer?.cancel();
    _requestSeq++;
    _lastText = updated;
    _suggestions = nextSuggestions;
    _isChecking = false;
    _notice = null;
    notifyListeners();

    return (
      text: updated,
      cursorOffset: suggestion.start + suggestion.replacement.length,
    );
  }

  void ignoreSuggestion(SpellingSuggestion suggestion, String currentText) {
    if (suggestion.start >= 0 &&
        suggestion.end <= currentText.length &&
        suggestion.start < suggestion.end) {
      final raw = currentText
          .substring(suggestion.start, suggestion.end)
          .trim();
      final norm = VietnameseTokenizer.normalizeToken(raw);
      if (norm.isNotEmpty) {
        _sessionIgnored.add(norm);
      }
      if (corrector case final HybridOfflineSpellingCorrector hybrid) {
        hybrid.ignoreWord(raw);
      }
    }

    _suggestions = _suggestions
        .where((s) => !(s.start == suggestion.start && s.end == suggestion.end))
        .toList();
    notifyListeners();
  }

  void reset() {
    _debounceTimer?.cancel();
    _requestSeq++;
    _lastText = '';
    _suggestions = const [];
    _isChecking = false;
    _notice = null;
    _sessionIgnored.clear();
    if (corrector case final HybridOfflineSpellingCorrector hybrid) {
      hybrid.clearIgnoredWords();
    }
    notifyListeners();
  }

  Future<void> _runCheck(String text, {required bool thorough}) async {
    final seq = ++_requestSeq;
    _isChecking = true;
    _notice = null;
    notifyListeners();

    try {
      final List<SpellingSuggestion> rawSuggestions;
      if (corrector case final HybridOfflineSpellingCorrector hybrid) {
        rawSuggestions = await hybrid.suggestWithOptions(
          text,
          maxIterations: thorough ? 2 : 1,
        );
      } else {
        rawSuggestions = await corrector.suggest(text);
      }

      if (_disposed || seq != _requestSeq || text != _lastText) {
        return;
      }

      final filtered = <SpellingSuggestion>[];
      for (final s in rawSuggestions) {
        if (s.start < 0 || s.end <= s.start || s.end > text.length) {
          continue;
        }
        final slice = text.substring(s.start, s.end).trim();
        final norm = VietnameseTokenizer.normalizeToken(slice);
        if (_sessionIgnored.contains(norm)) {
          continue;
        }
        filtered.add(s);
      }

      _suggestions = filtered;
      _isChecking = false;
      _notice = thorough && filtered.isEmpty
          ? 'Chưa tìm thấy lỗi trong các cụm từ đã hỗ trợ.'
          : null;
      notifyListeners();
    } catch (_) {
      if (_disposed || seq != _requestSeq || text != _lastText) {
        return;
      }
      _suggestions = const [];
      _isChecking = false;
      _notice = 'Không kiểm tra được chính tả. Hãy thử lại.';
      notifyListeners();
    } finally {
      if (!_disposed && seq == _requestSeq && _isChecking) {
        _isChecking = false;
        notifyListeners();
      }
    }
  }

  static List<SpellingSuggestion> _shiftSuggestionsOnEdit(
    List<SpellingSuggestion> current,
    String oldText,
    String newText,
  ) {
    if (current.isEmpty) {
      return const [];
    }
    final oldLen = oldText.length;
    final newLen = newText.length;

    var prefix = 0;
    while (prefix < oldLen &&
        prefix < newLen &&
        oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
      prefix++;
    }

    var suffix = 0;
    while (suffix < oldLen - prefix &&
        suffix < newLen - prefix &&
        oldText.codeUnitAt(oldLen - 1 - suffix) ==
            newText.codeUnitAt(newLen - 1 - suffix)) {
      suffix++;
    }

    final oldEditEnd = oldLen - suffix;
    final delta = newLen - oldLen;
    final shifted = <SpellingSuggestion>[];

    for (final s in current) {
      if (s.end <= prefix) {
        shifted.add(s);
      } else if (s.start >= oldEditEnd) {
        final newStart = s.start + delta;
        final newEnd = s.end + delta;
        if (newStart >= 0 && newEnd <= newLen && newStart < newEnd) {
          shifted.add(
            SpellingSuggestion(
              start: newStart,
              end: newEnd,
              replacement: s.replacement,
            ),
          );
        }
      }
    }
    return shifted;
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    super.dispose();
  }
}
