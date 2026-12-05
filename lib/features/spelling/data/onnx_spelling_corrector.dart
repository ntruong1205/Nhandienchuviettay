import 'dart:collection';

import '../domain/spelling_corrector.dart';
import 'onnx_spelling_engine.dart';
import 'vietnamese_tokenizer.dart';

final class OnnxSpellingCorrector implements SpellingCorrector {
  OnnxSpellingCorrector({
    required this.runtime,
    this.threshold = 0.55,
    this.defaultIterations = 2,
    this.maxCacheEntries = 128,
  });

  final OnnxSpellingRuntime runtime;
  final double threshold;
  final int defaultIterations;
  final int maxCacheEntries;

  final LinkedHashMap<String, Map<int, String>> _cache = LinkedHashMap();

  @override
  Future<List<SpellingSuggestion>> suggest(String text) {
    return suggestWithOptions(text, maxIterations: defaultIterations);
  }

  Future<List<SpellingSuggestion>> suggestWithOptions(
    String text, {
    int? maxIterations,
  }) async {
    final segments = VietnameseTokenizer.segment(text);
    if (segments.isEmpty) {
      return const [];
    }

    final vocab = await runtime.loadVocab();
    final passes = (maxIterations ?? defaultIterations).clamp(1, 5);
    final suggestions = <SpellingSuggestion>[];

    for (final segment in segments) {
      final origTokens = segment.tokens
          .map((t) => t.normalized)
          .toList(growable: false);
      final cacheKey = '$passes|${origTokens.join('\u001f')}';

      Map<int, String>? edits = _readCache(cacheKey);
      if (edits == null) {
        edits = await _inferSegment(origTokens, vocab, passes);
        _writeCache(cacheKey, edits);
      }

      for (final entry in edits.entries) {
        final token = segment.tokens[entry.key];
        final replacement = VietnameseTokenizer.preserveCase(
          token.raw,
          entry.value,
        );
        if (replacement == token.raw) {
          continue;
        }
        suggestions.add(
          SpellingSuggestion(
            start: token.start,
            end: token.end,
            replacement: replacement,
          ),
        );
      }
    }

    suggestions.sort((a, b) => a.start.compareTo(b.start));
    return suggestions;
  }

  Future<Map<int, String>> _inferSegment(
    List<String> origTokens,
    SpellingVocab vocab,
    int passes,
  ) async {
    final curTokens = List<String>.from(origTokens);
    for (var pass = 0; pass < passes; pass++) {
      final encoded = VietnameseTokenizer.encode(curTokens, vocab);
      final pred = await runtime.run(encoded);
      var dirty = false;

      for (var i = 0; i < curTokens.length; i++) {
        if (pred.errProbs[i] < threshold) {
          continue;
        }
        final candId = pred.corrIds[i];
        if (vocab.isSpecialId(candId)) {
          continue;
        }
        final candWord = vocab.wordForId(candId);
        if (candWord != curTokens[i]) {
          curTokens[i] = candWord;
          dirty = true;
        }
      }
      if (!dirty) {
        break;
      }
    }

    final finalEdits = <int, String>{};
    for (var i = 0; i < origTokens.length; i++) {
      if (curTokens[i] != origTokens[i]) {
        finalEdits[i] = curTokens[i];
      }
    }
    return finalEdits;
  }

  Map<int, String>? _readCache(String key) {
    final hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit;
    }
    return hit;
  }

  void _writeCache(String key, Map<int, String> value) {
    if (maxCacheEntries <= 0) {
      return;
    }
    _cache.remove(key);
    if (_cache.length >= maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = value;
  }

  void clearCache() => _cache.clear();

  Future<void> dispose() => runtime.dispose();
}
