import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:unorm_dart/unorm_dart.dart' as unorm;

final class IndexedToken {
  const IndexedToken({
    required this.start,
    required this.end,
    required this.raw,
    required this.normalized,
  });

  /// Inclusive UTF-16 offset in the original text.
  final int start;

  /// Exclusive UTF-16 offset in the original text.
  final int end;

  final String raw;
  final String normalized;
}

final class TokenSegment {
  const TokenSegment(this.tokens);

  final List<IndexedToken> tokens;
}

final class EncodedSegment {
  const EncodedSegment({
    required this.wordIds,
    required this.charIds,
    required this.wordCount,
    required this.maxCharLen,
  });

  final Int64List wordIds;
  final Int64List charIds;
  final int wordCount;
  final int maxCharLen;
}

final class SpellingVocab {
  SpellingVocab({
    required List<String> idToWord,
    required List<String> idToChar,
  }) : _idToWord = idToWord,
       _wordToId = {for (var i = 0; i < idToWord.length; i++) idToWord[i]: i},
       _charToId = {for (var i = 0; i < idToChar.length; i++) idToChar[i]: i};

  factory SpellingVocab.fromJsonStrings({
    required String wordVocabJson,
    required String charVocabJson,
  }) {
    final words = (jsonDecode(wordVocabJson) as List<dynamic>).cast<String>();
    final chars = (jsonDecode(charVocabJson) as List<dynamic>).cast<String>();
    return SpellingVocab(idToWord: words, idToChar: chars);
  }

  static const int padId = 0;
  static const int unkId = 1;

  final List<String> _idToWord;
  final Map<String, int> _wordToId;
  final Map<String, int> _charToId;

  int wordId(String token) => _wordToId[token] ?? unkId;

  String wordForId(int id) {
    if (id < 0 || id >= _idToWord.length) {
      return _idToWord[unkId];
    }
    return _idToWord[id];
  }

  int charId(String ch) => _charToId[ch] ?? unkId;

  bool isSpecialId(int id) => id == padId || id == unkId;
}

abstract final class VietnameseTokenizer {
  static const int defaultMaxLen = 192;
  static const int defaultMaxWordLen = 24;

  static const List<(String, String)> _toneNorm = [
    ('òa', 'oà'),
    ('óa', 'oá'),
    ('ỏa', 'oả'),
    ('õa', 'oã'),
    ('ọa', 'oạ'),
    ('òe', 'oè'),
    ('óe', 'oé'),
    ('ỏe', 'oẻ'),
    ('õe', 'oẽ'),
    ('ọe', 'oẹ'),
    ('ùy', 'uỳ'),
    ('úy', 'uý'),
    ('ủy', 'uỷ'),
    ('ũy', 'uỹ'),
    ('ụy', 'uỵ'),
  ];

  static final RegExp _nonWhitespace = RegExp(r'\S+');
  static final RegExp _punctRe = RegExp(
    r'''([!"#$%&'()*+,\-./:;<=>?@\[\\\]^_`{|}~“”‘’…–])''',
  );
  static const Set<String> _sentenceSplitters = {'.', '!', '?', ';'};

  static String normalizeToken(String token) {
    var normalized = unorm.nfc(token).toLowerCase();
    for (final (oldForm, newForm) in _toneNorm) {
      normalized = normalized.replaceAll(oldForm, newForm);
    }
    return normalized;
  }

  static List<TokenSegment> segment(String text, {int maxLen = defaultMaxLen}) {
    if (text.isEmpty || maxLen <= 0) {
      return const [];
    }

    final segments = <TokenSegment>[];
    var lineStart = 0;
    while (lineStart <= text.length) {
      final newlineIdx = text.indexOf('\n', lineStart);
      final lineEnd = newlineIdx == -1 ? text.length : newlineIdx;
      final line = text.substring(lineStart, lineEnd);

      final lineTokens = _tokenizeLine(line, lineStart);
      if (lineTokens.isNotEmpty) {
        _appendChunked(lineTokens, maxLen, segments);
      }

      if (newlineIdx == -1) {
        break;
      }
      lineStart = newlineIdx + 1;
    }
    return segments;
  }

  static List<IndexedToken> _tokenizeLine(String line, int baseOffset) {
    final tokens = <IndexedToken>[];
    for (final runMatch in _nonWhitespace.allMatches(line)) {
      final run = runMatch.group(0)!;
      final runBase = baseOffset + runMatch.start;
      var cursor = 0;

      for (final punctMatch in _punctRe.allMatches(run)) {
        if (punctMatch.start > cursor) {
          final slice = run.substring(cursor, punctMatch.start);
          tokens.add(
            IndexedToken(
              start: runBase + cursor,
              end: runBase + punctMatch.start,
              raw: slice,
              normalized: normalizeToken(slice),
            ),
          );
        }
        final punct = punctMatch.group(0)!;
        tokens.add(
          IndexedToken(
            start: runBase + punctMatch.start,
            end: runBase + punctMatch.end,
            raw: punct,
            normalized: normalizeToken(punct),
          ),
        );
        cursor = punctMatch.end;
      }

      if (cursor < run.length) {
        final tail = run.substring(cursor);
        tokens.add(
          IndexedToken(
            start: runBase + cursor,
            end: runBase + run.length,
            raw: tail,
            normalized: normalizeToken(tail),
          ),
        );
      }
    }
    return tokens;
  }

  static void _appendChunked(
    List<IndexedToken> tokens,
    int maxLen,
    List<TokenSegment> out,
  ) {
    var start = 0;
    while (start < tokens.length) {
      final remaining = tokens.length - start;
      if (remaining <= maxLen) {
        out.add(TokenSegment(tokens.sublist(start)));
        break;
      }

      var end = start + maxLen;
      final searchFloor = math.max(start + 1, end - 32);
      for (var i = end - 1; i >= searchFloor; i--) {
        if (_sentenceSplitters.contains(tokens[i].normalized)) {
          end = i + 1;
          break;
        }
      }
      out.add(TokenSegment(tokens.sublist(start, end)));
      start = end;
    }
  }

  static EncodedSegment encode(
    List<String> normalizedTokens,
    SpellingVocab vocab, {
    int maxWordLen = defaultMaxWordLen,
  }) {
    final wordCount = normalizedTokens.length;
    var maxCharLen = 1;
    final tokenRunes = List<List<int>>.filled(wordCount, const []);
    for (var i = 0; i < wordCount; i++) {
      final runes = normalizedTokens[i].runes.take(maxWordLen).toList();
      tokenRunes[i] = runes;
      if (runes.length > maxCharLen) {
        maxCharLen = runes.length;
      }
    }

    final wordIds = Int64List(wordCount);
    final charIds = Int64List(wordCount * maxCharLen);
    for (var i = 0; i < wordCount; i++) {
      wordIds[i] = vocab.wordId(normalizedTokens[i]);
      final runes = tokenRunes[i];
      final rowOffset = i * maxCharLen;
      for (var j = 0; j < runes.length; j++) {
        charIds[rowOffset + j] = vocab.charId(String.fromCharCode(runes[j]));
      }
    }

    return EncodedSegment(
      wordIds: wordIds,
      charIds: charIds,
      wordCount: wordCount,
      maxCharLen: maxCharLen,
    );
  }

  static String preserveCase(String original, String replacement) {
    if (original.isEmpty || replacement.isEmpty) {
      return replacement;
    }
    if (original.toLowerCase() == replacement) {
      return original;
    }
    if (original == original.toUpperCase() &&
        original != original.toLowerCase()) {
      return replacement.toUpperCase();
    }
    final firstRune = original.runes.first;
    final firstChar = String.fromCharCode(firstRune);
    if (firstChar == firstChar.toUpperCase() &&
        firstChar != firstChar.toLowerCase()) {
      final repFirst = String.fromCharCode(replacement.runes.first);
      return repFirst.toUpperCase() + replacement.substring(repFirst.length);
    }
    return replacement;
  }
}
