import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../domain/spelling_corrector.dart';
import 'onnx_spelling_corrector.dart';
import 'vietnamese_tokenizer.dart';

typedef AiSuggestFn = Future<List<SpellingSuggestion>> Function(
  String text, {
  int? maxIterations,
});

final class HybridOfflineSpellingCorrector implements SpellingCorrector {
  HybridOfflineSpellingCorrector({
    required this.ruleCorrector,
    required OnnxSpellingCorrector? aiCorrector,
    this.aiTimeout = const Duration(seconds: 20),
  }) : _aiSuggest = aiCorrector == null
           ? null
           : ((text, {maxIterations}) => aiCorrector.suggestWithOptions(
               text,
               maxIterations: maxIterations,
             )),
       _aiAvailable = aiCorrector != null;

  @visibleForTesting
  HybridOfflineSpellingCorrector.withCustomAi({
    required this.ruleCorrector,
    required AiSuggestFn aiSuggest,
    this.aiTimeout = const Duration(seconds: 20),
  }) : _aiSuggest = ((text, {maxIterations}) =>
           aiSuggest(text, maxIterations: maxIterations)),
       _aiAvailable = true;

  final SpellingCorrector ruleCorrector;
  final AiSuggestFn? _aiSuggest;
  final Duration aiTimeout;

  final Set<String> _ignoredWords = <String>{};
  bool _aiAvailable;

  bool get isAiAvailable => _aiAvailable;

  Set<String> get ignoredWords => UnmodifiableSetView(_ignoredWords);

  void ignoreWord(String rawWord) {
    final normalized = VietnameseTokenizer.normalizeToken(rawWord.trim());
    if (normalized.isNotEmpty) {
      _ignoredWords.add(normalized);
    }
  }

  void clearIgnoredWords() => _ignoredWords.clear();

  @override
  Future<List<SpellingSuggestion>> suggest(String text) {
    return suggestWithOptions(text);
  }

  Future<List<SpellingSuggestion>> suggestWithOptions(
    String text, {
    int? maxIterations,
  }) async {
    if (text.trim().isEmpty) {
      return const [];
    }

    final results = await Future.wait([
      ruleCorrector.suggest(text),
      _safeAiSuggest(text, maxIterations: maxIterations),
    ]);

    final ruleSpans = <SpellingSuggestion>[];
    final accepted = <SpellingSuggestion>[];
    for (final suggestion in results[0]) {
      if (!_isValidRange(suggestion, text)) {
        continue;
      }
      ruleSpans.add(suggestion);
      if (!_isIgnored(suggestion, text)) {
        accepted.add(suggestion);
      }
    }

    for (final suggestion in results[1]) {
      if (!_isValidRange(suggestion, text) || _isIgnored(suggestion, text)) {
        continue;
      }
      final overlaps = ruleSpans.any(
        (existing) =>
            existing.start < suggestion.end && suggestion.start < existing.end,
      );
      if (!overlaps) {
        accepted.add(suggestion);
      }
    }

    accepted.sort((a, b) => a.start.compareTo(b.start));
    return accepted;
  }

  Future<List<SpellingSuggestion>> _safeAiSuggest(
    String text, {
    int? maxIterations,
  }) async {
    final fn = _aiSuggest;
    if (fn == null || !_aiAvailable) {
      return const [];
    }
    try {
      return await fn(text, maxIterations: maxIterations).timeout(aiTimeout);
    } catch (error, stackTrace) {
      debugPrint('[HybridSpelling] AI fallback activated: $error\n$stackTrace');
      _aiAvailable = false;
      return const [];
    }
  }

  bool _isValidRange(SpellingSuggestion s, String text) {
    return s.start >= 0 && s.end > s.start && s.end <= text.length;
  }

  bool _isIgnored(SpellingSuggestion s, String text) {
    if (_ignoredWords.isEmpty) {
      return false;
    }
    final slice = text.substring(s.start, s.end).trim();
    return _ignoredWords.contains(VietnameseTokenizer.normalizeToken(slice));
  }
}
