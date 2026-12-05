import '../domain/spelling_corrector.dart';

final class VietnameseSpellingCorrector implements SpellingCorrector {
  const VietnameseSpellingCorrector();

  // Keep the same word count on both sides of each rule so the original
  // whitespace can be retained when applying a suggestion.
  static const _corrections = {
    'bổ xung': 'bổ sung',
    'chính tã': 'chính tả',
    'chử viết tay': 'chữ viết tay',
    'em di hoc': 'em đi học',
    'em di học': 'em đi học',
    'giử gìn': 'giữ gìn',
    'học xinh': 'học sinh',
    'kiễm tra': 'kiểm tra',
    'nhà chường': 'nhà trường',
    'quyễn vở': 'quyển vở',
    'sữa lổi': 'sửa lỗi',
    'sữa lỗi': 'sửa lỗi',
    'toi di hoc': 'tôi đi học',
    'tôi di học': 'tôi đi học',
    'trường hộc': 'trường học',
    'viếc chữ': 'viết chữ',
    'xắp xếp': 'sắp xếp',
  };

  static const _wordCharacters = r'\p{L}\p{M}\p{N}';
  static final _word = RegExp('[$_wordCharacters]+', unicode: true);
  static final _phrase = _buildPhrasePattern();

  static RegExp _buildPhrasePattern() {
    final phrases = _corrections.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final alternatives = phrases
        .map((phrase) {
          return phrase.split(' ').map(RegExp.escape).join(r'\s+');
        })
        .join('|');
    return RegExp(
      '(?<![$_wordCharacters])(?:$alternatives)(?![$_wordCharacters])',
      caseSensitive: false,
      unicode: true,
    );
  }

  @override
  Future<List<SpellingSuggestion>> suggest(String text) async {
    final suggestions = <SpellingSuggestion>[];

    for (final match in _phrase.allMatches(text)) {
      final original = match.group(0)!;
      final words = _word.allMatches(original).toList();
      final phrase = words
          .map((word) => word.group(0)!.toLowerCase())
          .join(' ');
      final correction = _corrections[phrase];
      if (correction == null) {
        continue;
      }

      final updated = StringBuffer();
      final replacements = correction.split(' ');
      var cursor = 0;
      for (var i = 0; i < words.length; i++) {
        final word = words[i];
        updated.write(original.substring(cursor, word.start));
        updated.write(_preserveCase(word.group(0)!, replacements[i]));
        cursor = word.end;
      }
      suggestions.add(
        SpellingSuggestion(
          start: match.start,
          end: match.end,
          replacement: updated.toString(),
        ),
      );
    }

    return suggestions;
  }

  static String _preserveCase(String original, String replacement) {
    if (original.toLowerCase() == replacement) {
      return original;
    }
    if (original == original.toUpperCase()) {
      return replacement.toUpperCase();
    }
    if (original[0] == original[0].toUpperCase()) {
      return replacement[0].toUpperCase() + replacement.substring(1);
    }
    return replacement;
  }
}
